import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'receipt.dart';
import 'theme.dart';
import 'util.dart';

/// رسم الوصل على Canvas. أبيض/أسود حادّ ليُطبع جيدًا على الطابعات الحرارية، وأنيق على الشاشة وفي واتساب.
/// width: 384 = ورق 58مم، 576 = ورق 80مم. كل المقاسات تتناسب مع العرض.
const Color _ink = Colors.black;
const Color _paper = Colors.white;
const Color _tint = Color(0xFFEDEDED); // يظهر على الشاشة ويُطبع أبيض

class _Cell {
  final String text;
  final double x;
  final double w;
  final TextAlign align;
  final bool bold;
  final TextDirection dir;
  final double size;
  final Color color;
  final String sub; // سطر صغير تحت النص (مثل الوحدة تحت الكمية)
  final double subSize;
  const _Cell(this.text, this.x, this.w, {this.align = TextAlign.right, this.bold = false, this.dir = TextDirection.rtl, this.size = 13, this.color = _ink, this.sub = '', this.subSize = 9.5});
}

class _KV {
  final String label;
  final String value;
  final bool bold;
  final bool ltr;
  final double size;
  const _KV(this.label, this.value, {this.bold = false, this.ltr = false, this.size = 13.5});
}

class _Lay {
  final Canvas? canvas;
  final double w;
  double y = 0;
  _Lay(this.canvas, this.w);

  TextPainter _tp(_Cell c) {
    final spans = <InlineSpan>[TextSpan(text: c.text, style: tx(c.size, w: c.bold ? FontWeight.w700 : FontWeight.w500, c: c.color, h: 1.3))];
    if (c.sub.isNotEmpty) spans.add(TextSpan(text: '\n${c.sub}', style: tx(c.subSize, w: FontWeight.w500, c: c.color, h: 1.2)));
    final tp = TextPainter(text: TextSpan(children: spans), textDirection: c.dir, textAlign: c.align);
    tp.layout(minWidth: c.w, maxWidth: c.w);
    return tp;
  }

  /// صفّ خلايا؛ ارتفاعه أطولها
  double row(List<_Cell> cells, {double gap = 5}) {
    var h = 0.0;
    final tps = <TextPainter>[];
    for (final c in cells) {
      final tp = _tp(c);
      tps.add(tp);
      h = math.max(h, tp.height);
    }
    if (canvas != null) {
      for (var i = 0; i < cells.length; i++) {
        tps[i].paint(canvas!, Offset(cells[i].x, y));
      }
    }
    y += h + gap;
    return h;
  }

  /// صفّ داخل شريط بارتفاع ثابت [height] (النص في الوسط عموديًا)
  void rowIn(List<_Cell> cells, double height) {
    final tps = cells.map(_tp).toList();
    if (canvas != null) {
      for (var i = 0; i < cells.length; i++) {
        tps[i].paint(canvas!, Offset(cells[i].x, y + (height - tps[i].height) / 2));
      }
    }
    y += height;
  }

  void space(double h) => y += h;

  /// خط منقّط رفيع
  void dots(double pad, {double thick = 1.2, double after = 6}) {
    if (canvas != null) {
      final p = Paint()
        ..color = _ink
        ..strokeWidth = thick;
      var x = pad;
      while (x < w - pad) {
        canvas!.drawLine(Offset(x, y), Offset(math.min(x + 1.6, w - pad), y), p);
        x += 3.4;
      }
    }
    y += after;
  }

  /// خط متقطّع
  void dash(double pad, {double thick = 1.4, double after = 8}) {
    if (canvas != null) {
      final p = Paint()
        ..color = _ink
        ..strokeWidth = thick;
      var x = pad;
      while (x < w - pad) {
        canvas!.drawLine(Offset(x, y), Offset(math.min(x + 5, w - pad), y), p);
        x += 9;
      }
    }
    y += after;
  }

  void solid(double pad, {double thick = 2, double after = 8}) {
    canvas?.drawLine(Offset(pad, y), Offset(w - pad, y), Paint()..color = _ink..strokeWidth = thick);
    y += after;
  }

  void fillBox(double x, double top, double width, double height, {Color color = _ink, double radius = 8}) {
    canvas?.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, top, width, height), Radius.circular(radius)), Paint()..color = color..style = PaintingStyle.fill);
  }

  void strokeBox(double x, double top, double width, double height, {double thick = 1.6, double radius = 8}) {
    canvas?.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, top, width, height), Radius.circular(radius)),
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = thick,
    );
  }

  void vline(double x, double top, double bottom, {double thick = 1.2}) {
    canvas?.drawLine(Offset(x, top), Offset(x, bottom), Paint()..color = _ink..strokeWidth = thick);
  }

  /// شريط ملوّن بنص في وسطه (عنوان الوثيقة، أسماء الشركات)
  double bar(String text, double x, double width, {required double size, Color bg = _ink, Color fg = _paper, double padV = 6, double radius = 8, String sub = '', double subSize = 10, bool outline = false}) {
    final tp = _tp(_Cell(text, x + 8, width - 16, align: TextAlign.center, bold: true, size: size, color: fg, sub: sub, subSize: subSize));
    final h = tp.height + padV * 2;
    if (canvas != null) {
      fillBox(x, y, width, h, color: bg, radius: radius);
      if (outline) strokeBox(x, y, width, h, radius: radius);
      tp.paint(canvas!, Offset(x + 8, y + padV));
    }
    y += h;
    return h;
  }

  /// جدول مفتاح/قيمة داخل إطار: عمود التسمية يمينًا، وفواصل رفيعة بين الصفوف.
  /// [valueLeft] = القيمة ملاصقة للحافة اليسرى (للأرقام)، وإلا ملاصقة للتسمية.
  void kvBox(List<_KV> rows, double pad, double inner, double k, {double labelRatio = 0.27, bool valueLeft = false}) {
    if (rows.isEmpty) return;
    final top = y;
    final labelW = inner * labelRatio;
    final px = 8 * k;
    final xLabel = pad + inner - labelW;
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      y += 4 * k;
      row(<_Cell>[
        _Cell(r.label, xLabel, labelW - px, size: 12 * k, bold: false),
        _Cell(r.value, pad + px, inner - labelW - px * 1.6, align: valueLeft ? TextAlign.left : TextAlign.right, dir: r.ltr ? TextDirection.ltr : TextDirection.rtl, bold: r.bold, size: r.size * k),
      ], gap: 4 * k);
      if (i < rows.length - 1) dots(pad + 4 * k, after: 0);
    }
    final bottom = y;
    strokeBox(pad, top, inner, bottom - top, thick: 1.6 * k, radius: 9 * k);
    if (!valueLeft) vline(xLabel, top, bottom, thick: 1.1 * k);
    y = bottom + 8 * k;
  }
}

void _draw(_Lay l, ReceiptData r) {
  final w = l.w;
  final k = w / 384.0;
  final pad = 16.0 * k;
  final inner = w - pad * 2;
  double fs(double v) => v * k;
  l.space(pad);

  // ── ترويسة الشركة
  if (r.business.isNotEmpty) {
    l.row(<_Cell>[_Cell(r.business, pad, inner, align: TextAlign.center, bold: true, size: fs(25))], gap: fs(2));
  }
  final contact = <String>[if (r.businessAddress.isNotEmpty) r.businessAddress, if (r.businessPhone.isNotEmpty) 'هاتف: ${r.businessPhone}'].join('   •   ');
  if (contact.isNotEmpty) l.row(<_Cell>[_Cell(contact, pad, inner, align: TextAlign.center, size: fs(12))], gap: fs(2));
  if (r.businessIds.isNotEmpty) l.row(<_Cell>[_Cell(r.businessIds, pad, inner, align: TextAlign.center, dir: TextDirection.ltr, size: fs(11), bold: true)], gap: fs(2));
  l.space(fs(5));
  l.solid(pad, thick: fs(3), after: fs(3));
  l.solid(pad, thick: fs(1), after: fs(9));

  // ── عنوان الوثيقة
  l.bar(r.isPayment ? 'سند قبض' : 'وصل تسليم', pad, inner, size: fs(21), padV: fs(7), radius: fs(9), sub: r.isPayment ? 'REÇU DE PAIEMENT' : 'BON DE LIVRAISON', subSize: fs(10));
  l.space(fs(9));

  // ── بيانات الوصل والزبون
  l.kvBox(<_KV>[
    _KV('رقم الوصل', '#${r.no}', bold: true, ltr: true, size: 15),
    _KV('التاريخ', '${dayNameAr(r.time)}  ${dmy(r.time)}  •  ${hhmm(r.time)}', bold: true, size: 13),
    _KV('العميل', r.shop, bold: true, size: 15),
    if (r.shopOwner.isNotEmpty) _KV('صاحب المحل', r.shopOwner),
    if (r.shopPhone.isNotEmpty) _KV('هاتفه', r.shopPhone, ltr: true),
    if (r.shopAddress.isNotEmpty) _KV('العنوان', r.shopAddress, size: 12.5),
    _KV('المندوب', r.worker, bold: true),
  ], pad, inner, k);
  l.space(fs(3));

  if (!r.isPayment) {
    final idxW = inner * 0.09;
    final nameW = inner * 0.37;
    final qtyW = inner * 0.13;
    final prW = inner * 0.20;
    final totW = inner * 0.21;
    final xIdx = pad + inner - idxW;
    final xName = xIdx - nameW;
    final xQty = xName - qtyW;
    final xPr = xQty - prW;
    final xTot = pad;
    var n = 0;
    for (final g in r.groups) {
      if (g.company.isNotEmpty) {
        l.bar('الشركة: ${g.company}', pad, inner, size: fs(14), bg: _tint, fg: _ink, padV: fs(5), radius: fs(8), outline: true);
        l.space(fs(5));
      }
      // رأس الجدول
      final hh = fs(26);
      final top = l.y;
      l.fillBox(pad, top, inner, hh, radius: fs(7));
      l.rowIn(<_Cell>[
        _Cell('#', xIdx, idxW, align: TextAlign.center, bold: true, size: fs(11.5), color: _paper),
        _Cell('الصنف', xName, nameW - fs(4), bold: true, size: fs(11.5), color: _paper),
        _Cell('الكمية', xQty, qtyW, align: TextAlign.center, bold: true, size: fs(11.5), color: _paper),
        _Cell('السعر', xPr, prW, align: TextAlign.center, bold: true, size: fs(11.5), color: _paper),
        _Cell('المجموع', xTot + fs(4), totW - fs(4), align: TextAlign.left, bold: true, size: fs(11.5), color: _paper),
      ], hh);
      l.space(fs(5));
      for (var i = 0; i < g.lines.length; i++) {
        final ln = g.lines[i];
        n++;
        l.row(<_Cell>[
          _Cell('$n', xIdx, idxW, align: TextAlign.center, dir: TextDirection.ltr, size: fs(12), bold: true),
          _Cell(ln.name, xName, nameW - fs(4), size: fs(13.5), bold: true),
          _Cell(qtyStr(ln.qty), xQty, qtyW, align: TextAlign.center, dir: TextDirection.ltr, size: fs(15), bold: true, sub: ln.unit, subSize: fs(9.5)),
          _Cell(money(ln.price), xPr, prW, align: TextAlign.center, dir: TextDirection.ltr, size: fs(12.5)),
          _Cell(money(ln.total), xTot + fs(4), totW - fs(4), align: TextAlign.left, dir: TextDirection.ltr, size: fs(14), bold: true),
        ], gap: fs(5));
        if (i < g.lines.length - 1) l.dots(pad, after: fs(5));
      }
      if (r.multiCompany) {
        l.solid(pad, thick: fs(1.2), after: fs(5));
        l.row(<_Cell>[
          _Cell('مجموع ${g.company.isEmpty ? 'أخرى' : g.company}', pad + totW, inner - totW, size: fs(12.5), bold: true),
          _Cell(money(g.subtotal), xTot + fs(4), totW - fs(4), align: TextAlign.left, dir: TextDirection.ltr, bold: true, size: fs(14)),
        ]);
      }
      l.space(fs(8));
    }
    l.solid(pad, thick: fs(1.6), after: fs(6));
    l.row(<_Cell>[_Cell('عدد الأصناف: ${r.itemCount}     •     إجمالي الكميات: ${qtyStr(r.qtyTotal)}', pad, inner, align: TextAlign.center, size: fs(11.5))], gap: fs(7));
  }

  // ── الإجمالي (شريط داكن كبير)
  final topTotal = l.y;
  final label = r.isPayment ? 'المبلغ المستلَم' : 'الإجمالي';
  final labelTp = l._tp(_Cell('$label (${r.currency})', pad + inner * 0.5, inner * 0.5 - fs(12), bold: true, size: fs(15), color: _paper));
  final amountTp = l._tp(_Cell(money(r.total), pad + fs(12), inner * 0.5 - fs(12), align: TextAlign.left, dir: TextDirection.ltr, bold: true, size: fs(27), color: _paper));
  final bh = math.max(labelTp.height, amountTp.height) + fs(16);
  l.fillBox(pad, topTotal, inner, bh, radius: fs(10));
  if (l.canvas != null) {
    labelTp.paint(l.canvas!, Offset(pad + inner * 0.5, topTotal + (bh - labelTp.height) / 2));
    amountTp.paint(l.canvas!, Offset(pad + fs(12), topTotal + (bh - amountTp.height) / 2));
  }
  l.y = topTotal + bh + fs(8);

  // ── المدفوع والمتبقي
  if (!r.isPayment) {
    l.kvBox(<_KV>[
      _KV('المدفوع', '${money(r.paid)} ${r.currency}', ltr: true, bold: true, size: 14.5),
      if (r.remaining > 0.5) _KV('المتبقي', '${money(r.remaining)} ${r.currency}', ltr: true, bold: true, size: 14.5),
    ], pad, inner, k, labelRatio: 0.5, valueLeft: true);
    // ختم الحالة
    final paidAll = r.remaining <= 0.5;
    final stamp = paidAll ? 'مدفوع بالكامل' : 'دَيْن: ${money(r.remaining)} ${r.currency}';
    final sw = inner * 0.62;
    l.bar(stamp, pad + (inner - sw) / 2, sw, size: fs(13.5), bg: _paper, fg: _ink, padV: fs(5), radius: fs(18), outline: true);
    l.space(fs(9));
  }

  // ── كشف الحساب
  if (r.prevBalance != null && r.newBalance != null) {
    l.kvBox(<_KV>[
      _KV('الرصيد السابق', '${money(r.prevBalance!)} ${r.currency}', ltr: true, size: 13.5),
      _KV(r.isPayment ? 'المتبقي عليه' : 'إجمالي المستحق', '${money(r.newBalance!)} ${r.currency}', ltr: true, bold: true, size: 15.5),
    ], pad, inner, k, labelRatio: 0.5, valueLeft: true);
  }
  l.space(fs(4));

  // ── التوقيعات
  final gap = fs(10);
  final bw = (inner - gap) / 2;
  final sigH = fs(64);
  final topSig = l.y;
  for (var i = 0; i < 2; i++) {
    final x = i == 0 ? pad + bw + gap : pad; // اليمين: المستلم، اليسار: المندوب
    l.strokeBox(x, topSig, bw, sigH, thick: fs(1.4), radius: fs(9));
    final tp = l._tp(_Cell(i == 0 ? 'توقيع المستلم' : 'توقيع المندوب', x + fs(6), bw - fs(12), align: TextAlign.center, bold: true, size: fs(11.5)));
    if (l.canvas != null) tp.paint(l.canvas!, Offset(x + fs(6), topSig + fs(6)));
  }
  l.y = topSig + sigH + fs(12);

  // ── ذيل
  l.dash(pad, after: fs(9));
  l.row(<_Cell>[_Cell(r.footer, pad, inner, align: TextAlign.center, bold: true, size: fs(14.5))], gap: fs(4));
  l.space(fs(16));
}

Future<void> _fonts() async {
  try {
    await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 4));
  } catch (_) {
    // بلا إنترنت: يُستعمل الخط الاحتياطي
  }
}

/// يرسم الوصل ويعيد صورة. scale>1 لصور أوضح (واتساب).
Future<ui.Image> renderReceipt(ReceiptData r, {int width = 384, double scale = 1}) async {
  final warm = _Lay(null, width.toDouble());
  _draw(warm, r); // يطلب الخطوط
  await _fonts();
  final measure = _Lay(null, width.toDouble());
  _draw(measure, r);
  final h = measure.y.ceil() + 8;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.scale(scale, scale);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), h.toDouble()), Paint()..color = _paper);
  final lay = _Lay(canvas, width.toDouble());
  _draw(lay, r);
  // إطار خارجي رفيع
  final k = width / 384.0;
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(5 * k, 5 * k, width - 10 * k, h - 10 * k), Radius.circular(12 * k)),
    Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 * k,
  );
  final pic = rec.endRecording();
  return pic.toImage((width * scale).round(), (h * scale).round());
}

Future<Uint8List> receiptPng(ReceiptData r, {int width = 384, double scale = 2}) async {
  final img = await renderReceipt(r, width: width, scale: scale);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

class RawBitmap {
  final Uint8List rgba;
  final int w;
  final int h;
  RawBitmap(this.rgba, this.w, this.h);
}

Future<RawBitmap> receiptRaw(ReceiptData r, {int width = 384}) async {
  final img = await renderReceipt(r, width: width, scale: 1);
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return RawBitmap(bd!.buffer.asUint8List(), img.width, img.height);
}
