import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'receipt.dart';
import 'util.dart';

/// رسم الوصل على Canvas (أبيض/أسود حادّ للطابعات الحرارية). width: 384 = ورق 58مم، 576 = ورق 80مم.
class _Cell {
  final String text;
  final double x;
  final double w;
  final TextAlign align;
  final bool bold;
  final TextDirection dir;
  final double size;
  final Color color;
  const _Cell(this.text, this.x, this.w, {this.align = TextAlign.right, this.bold = false, this.dir = TextDirection.rtl, this.size = 13, this.color = Colors.black});
}

class _Lay {
  final Canvas? canvas;
  final double w;
  double y = 0;
  _Lay(this.canvas, this.w);

  TextPainter _tp(_Cell c) {
    final tp = TextPainter(
      text: TextSpan(
        text: c.text,
        style: TextStyle(color: c.color, fontSize: c.size, fontWeight: c.bold ? FontWeight.w800 : FontWeight.w500, height: 1.28),
      ),
      textDirection: c.dir,
      textAlign: c.align,
    );
    tp.layout(minWidth: c.w, maxWidth: c.w);
    return tp;
  }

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

  void space(double h) => y += h;

  void dash(double pad, {double thick = 1.4}) {
    if (canvas != null) {
      final p = Paint()
        ..color = Colors.black
        ..strokeWidth = thick;
      var x = pad;
      while (x < w - pad) {
        canvas!.drawLine(Offset(x, y), Offset(math.min(x + 5, w - pad), y), p);
        x += 9;
      }
    }
    y += 8;
  }

  void solid(double pad, {double thick = 2}) {
    canvas?.drawLine(Offset(pad, y), Offset(w - pad, y), Paint()..color = Colors.black..strokeWidth = thick);
    y += 8;
  }

  void box(double x, double top, double width, double height, {bool fill = true}) {
    canvas?.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, top, width, height), const Radius.circular(6)),
      Paint()
        ..color = Colors.black
        ..style = (fill ? PaintingStyle.fill : PaintingStyle.stroke)
        ..strokeWidth = 2,
    );
  }
}

void _draw(_Lay l, ReceiptData r) {
  final w = l.w;
  final k = w / 384.0;
  final pad = 14.0 * k;
  final inner = w - pad * 2;
  double fs(double v) => v * k;
  const rtl = TextDirection.rtl;
  l.space(pad);

  // ترويسة
  final head = r.business.isNotEmpty ? r.business : (r.isPayment ? 'سند قبض' : 'وصل تسليم');
  l.row(<_Cell>[_Cell(head, pad, inner, align: TextAlign.center, bold: true, size: fs(22))], gap: 2);
  final sub = <String>[if (r.businessAddress.isNotEmpty) r.businessAddress, if (r.businessPhone.isNotEmpty) '☎ ${r.businessPhone}'].join('   ');
  if (sub.isNotEmpty) l.row(<_Cell>[_Cell(sub, pad, inner, align: TextAlign.center, size: fs(12))], gap: 2);
  l.space(fs(4));
  l.solid(pad);

  // عنوان + رقم
  l.row(<_Cell>[
    _Cell(r.isPayment ? 'سند قبض' : 'وصل تسليم', pad + inner * 0.38, inner * 0.62, bold: true, size: fs(18)),
    _Cell('#${r.no}', pad, inner * 0.38, align: TextAlign.left, dir: TextDirection.ltr, bold: true, size: fs(14)),
  ]);
  l.dash(pad);

  // معلومات
  void info(String a, String b) {
    l.row(<_Cell>[
      _Cell(a, pad + inner * 0.72, inner * 0.28, size: fs(12.5)),
      _Cell(b, pad, inner * 0.72, bold: true, size: fs(13.5)),
    ], gap: 3);
  }

  info('التاريخ', '${dmy(r.time)}   ${hhmm(r.time)}');
  info('المحل', r.shop);
  if (r.shopOwner.isNotEmpty) info('صاحب المحل', r.shopOwner);
  info('المندوب', r.worker);
  l.dash(pad);

  if (!r.isPayment) {
    final nameW = inner * 0.40;
    final qtyW = inner * 0.14;
    final prW = inner * 0.22;
    final totW = inner * 0.24;
    final xName = pad + inner - nameW;
    final xQty = xName - qtyW;
    final xPr = xQty - prW;
    final xTot = pad;
    for (final g in r.groups) {
      if (g.company.isNotEmpty) {
        // شريط اسم الشركة (أبيض على أسود)
        final top = l.y;
        final bh = fs(30);
        l.box(pad, top, inner, bh);
        final tp = TextPainter(
          text: TextSpan(text: 'الشركة: ${g.company}', style: TextStyle(color: Colors.white, fontSize: fs(15), fontWeight: FontWeight.w800)),
          textDirection: rtl,
          textAlign: TextAlign.center,
        )..layout(minWidth: inner - 12, maxWidth: inner - 12);
        if (l.canvas != null) tp.paint(l.canvas!, Offset(pad + 6, top + (bh - tp.height) / 2));
        l.y = top + bh + fs(6);
      }
      l.row(<_Cell>[
        _Cell('الصنف', xName, nameW, bold: true, size: fs(11.5)),
        _Cell('الكمية', xQty, qtyW, align: TextAlign.center, bold: true, size: fs(11.5)),
        _Cell('السعر', xPr, prW, align: TextAlign.center, bold: true, size: fs(11.5)),
        _Cell('المجموع', xTot, totW, align: TextAlign.left, bold: true, size: fs(11.5)),
      ], gap: 2);
      l.solid(pad, thick: 1.2);
      for (final ln in g.lines) {
        l.row(<_Cell>[
          _Cell(ln.name, xName, nameW - 4, size: fs(13.5), bold: true),
          _Cell(qtyStr(ln.qty), xQty, qtyW, align: TextAlign.center, dir: TextDirection.ltr, size: fs(14), bold: true),
          _Cell(money(ln.price), xPr, prW, align: TextAlign.center, dir: TextDirection.ltr, size: fs(13)),
          _Cell(money(ln.total), xTot, totW, align: TextAlign.left, dir: TextDirection.ltr, size: fs(14), bold: true),
        ], gap: 5);
      }
      if (r.multiCompany) {
        l.dash(pad);
        l.row(<_Cell>[
          _Cell('مجموع ${g.company.isEmpty ? 'أخرى' : g.company}', pad + totW, inner - totW, size: fs(12.5)),
          _Cell(money(g.subtotal), xTot, totW, align: TextAlign.left, dir: TextDirection.ltr, bold: true, size: fs(14)),
        ]);
      }
      l.space(fs(4));
    }
    l.solid(pad);
  }

  // المجاميع
  void totalRow(String label, String value, {bool big = false}) {
    l.row(<_Cell>[
      _Cell(label, pad + inner * 0.45, inner * 0.55, bold: big, size: fs(big ? 18 : 13.5)),
      _Cell(value, pad, inner * 0.45, align: TextAlign.left, dir: TextDirection.ltr, bold: true, size: fs(big ? 22 : 14.5)),
    ], gap: big ? 6 : 3);
  }

  totalRow(r.isPayment ? 'المبلغ المستلَم (${r.currency})' : 'المجموع (${r.currency})', money(r.total), big: true);
  if (!r.isPayment) {
    totalRow('المدفوع', money(r.paid));
    if (r.remaining > 0) totalRow('المتبقي', money(r.remaining));
  }
  if (r.prevBalance != null && r.newBalance != null) {
    l.dash(pad);
    totalRow('الرصيد السابق', money(r.prevBalance!));
    totalRow('إجمالي المستحق', money(r.newBalance!));
  }
  l.space(fs(10));

  // التوقيعات
  l.row(<_Cell>[
    _Cell('توقيع المستلم', pad + inner / 2, inner / 2 - 6, align: TextAlign.center, size: fs(12)),
    _Cell('توقيع المندوب', pad, inner / 2 - 6, align: TextAlign.center, size: fs(12)),
  ], gap: fs(34));
  l.dash(pad);
  l.row(<_Cell>[_Cell(r.footer, pad, inner, align: TextAlign.center, bold: true, size: fs(14))], gap: 4);
  l.space(fs(14));
}

/// يرسم الوصل ويعيد صورة. scale>1 لصور أوضح (واتساب).
Future<ui.Image> renderReceipt(ReceiptData r, {int width = 384, double scale = 1}) async {
  final measure = _Lay(null, width.toDouble());
  _draw(measure, r);
  final h = measure.y.ceil() + 8;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.scale(scale, scale);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), h.toDouble()), Paint()..color = Colors.white);
  final lay = _Lay(canvas, width.toDouble());
  _draw(lay, r);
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
