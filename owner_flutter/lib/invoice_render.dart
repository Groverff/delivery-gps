import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'omodels.dart';
import 'pdf_lite.dart';
import 'theme.dart';
import 'util.dart';

/// رسم الفاتورة على صفحات A4 (1240×1754 بكسل ≈ 150 نقطة/بوصة)، أبيض وأسود وعربي/فرنسي.
const Color _ink = Color(0xFF111111);
const Color _gray = Color(0xFF555555);
const Color _lineC = Color(0xFF9A9A9A);
const Color _zebra = Color(0xFFF1F1F1);
const Color _paper = Colors.white;

const double _pw = 1240;
const double _ph = 1754;
const double _m = 64;
const double _inner = _pw - _m * 2;
const double _rowH = 42;
const double _thH = 54;
const double _footH = 56;

// أعمدة الجدول من اليمين إلى اليسار
const double _wIdx = 60;
const double _wName = 484;
const double _wQty = 124;
const double _wPu = 168;
const double _wTva = 96;
const double _wAmt = 180;
const double _xIdx = _pw - _m - _wIdx;
const double _xName = _xIdx - _wName;
const double _xQty = _xName - _wQty;
const double _xPu = _xQty - _wPu;
const double _xTva = _xPu - _wTva;
const double _xAmt = _xTva - _wAmt; // = _m

/// 12,345.67 (لاتينية، منزلتان عشريتان)
String _m2(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final ip = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) b.write(',');
    b.write(ip[i]);
  }
  return '${neg ? '-' : ''}$b.${parts[1]}';
}

String _date(int ts) {
  final p = dayKeyOf(ts).split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}

class _Pg {
  _Pg(this.canvas);
  final Canvas? canvas;
  double y = 0;

  TextPainter tp(String s, double w, {double size = 20, bool bold = false, TextAlign align = TextAlign.right, TextDirection dir = TextDirection.rtl, Color color = _ink, int? maxLines}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: tx(size, w: bold ? FontWeight.w700 : FontWeight.w500, c: color, h: 1.3)),
      textDirection: dir,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    );
    p.layout(minWidth: w, maxWidth: w);
    return p;
  }

  /// يرسم نصًا عند (x, yy) ويعيد ارتفاعه؛ لا يحرّك y
  double put(String s, double x, double yy, double w, {double size = 20, bool bold = false, TextAlign align = TextAlign.right, TextDirection dir = TextDirection.rtl, Color color = _ink, int? maxLines}) {
    final p = tp(s, w, size: size, bold: bold, align: align, dir: dir, color: color, maxLines: maxLines);
    if (canvas != null) p.paint(canvas!, Offset(x, yy));
    return p.height;
  }

  void fill(double x, double top, double w, double h, Color c, {double r = 0}) {
    canvas?.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, top, w, h), Radius.circular(r)), Paint()..color = c);
  }

  void stroke(double x, double top, double w, double h, {double r = 0, double t = 2, Color c = _ink}) {
    canvas?.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, top, w, h), Radius.circular(r)),
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = t,
    );
  }

  void hline(double x1, double x2, double yy, {double t = 1.5, Color c = _lineC}) {
    canvas?.drawLine(
      Offset(x1, yy),
      Offset(x2, yy),
      Paint()
        ..color = c
        ..strokeWidth = t,
    );
  }
}

// ───────────────────────── الترويسة ─────────────────────────
/// الصفحة الأولى: البائع (يمين) + عنوان الفاتورة ورقمها وتاريخها (يسار) + صندوق العميل. تعيد y بداية الجدول.
double _headerFirst(_Pg g, OInvoice inv) {
  final s = inv.seller;
  final sellerName = toS(s['name']).isEmpty ? 'شركتي' : toS(s['name']);
  const rightW = 640.0;
  const rx = _pw - _m - rightW;
  var y1 = _m;
  y1 += g.put(sellerName, rx, y1, rightW, size: 40, bold: true) + 4;
  if (toS(s['address']).isNotEmpty) y1 += g.put(toS(s['address']), rx, y1, rightW, size: 20, color: _gray) + 2;
  if (toS(s['phone']).isNotEmpty) y1 += g.put('الهاتف / Tél : ${toS(s['phone'])}', rx, y1, rightW, size: 20, color: _gray) + 2;
  final ids = <String>[
    if (toS(s['rc']).isNotEmpty) 'RC: ${toS(s['rc'])}',
    if (toS(s['nif']).isNotEmpty) 'NIF: ${toS(s['nif'])}',
    if (toS(s['nis']).isNotEmpty) 'NIS: ${toS(s['nis'])}',
    if (toS(s['ai']).isNotEmpty) 'AI: ${toS(s['ai'])}',
  ];
  if (ids.isNotEmpty) y1 += g.put(ids.join('    '), rx, y1, rightW, size: 19, bold: true, dir: TextDirection.ltr) + 2;

  const boxW = 420.0;
  g.fill(_m, _m, boxW, 120, _ink, r: 16);
  g.put('فاتورة', _m, _m + 10, boxW, size: 46, bold: true, color: _paper, align: TextAlign.center);
  g.put('FACTURE', _m, _m + 72, boxW, size: 26, bold: true, color: _paper, align: TextAlign.center, dir: TextDirection.ltr);
  var y2 = _m + 120 + 14.0;
  y2 += g.put('N° ${inv.no}', _m, y2, boxW, size: 27, bold: true, align: TextAlign.center, dir: TextDirection.ltr) + 4;
  y2 += g.put('التاريخ / Date : ${_date(inv.ts)}', _m, y2, boxW, size: 20, align: TextAlign.center) + 2;
  if (inv.dueTs > 0) y2 += g.put('الاستحقاق / Échéance : ${_date(inv.dueTs)}', _m, y2, boxW, size: 20, align: TextAlign.center) + 2;
  if (inv.isPaid) y2 += g.put('مدفوعة / PAYÉE', _m, y2, boxW, size: 21, bold: true, align: TextAlign.center) + 2;

  var top = math.max(y1, y2) + 24;

  // صندوق العميل
  final b = inv.buyer;
  final boxTop = top;
  const pad = 20.0;
  const colR = 640.0;
  const colL = 400.0;
  final xr = _pw - _m - pad - colR;
  final xl = _m + pad;
  var yr = boxTop + 14;
  yr += g.put('العميل / Client', xr, yr, colR, size: 17, bold: true, color: _gray) + 2;
  yr += g.put(toS(b['name']), xr, yr, colR, size: 32, bold: true, maxLines: 2) + 2;
  if (toS(b['owner']).isNotEmpty) yr += g.put('السيد(ة): ${toS(b['owner'])}', xr, yr, colR, size: 20, color: _gray) + 2;
  final addr = <String>[if (toS(b['address']).isNotEmpty) toS(b['address']), if (toS(b['commune']).isNotEmpty) toS(b['commune'])].join(' — ');
  if (addr.isNotEmpty) yr += g.put(addr, xr, yr, colR, size: 20, color: _gray, maxLines: 2) + 2;
  var yl = boxTop + 14;
  yl += g.put('البيانات الجبائية / Identifiants', xl, yl, colL, size: 17, bold: true, color: _gray, align: TextAlign.left, dir: TextDirection.ltr) + 2;
  final bids = <String>[
    if (toS(b['phone']).isNotEmpty) 'Tél: ${toS(b['phone'])}',
    if (toS(b['rc']).isNotEmpty) 'RC: ${toS(b['rc'])}',
    if (toS(b['nif']).isNotEmpty) 'NIF: ${toS(b['nif'])}',
    if (toS(b['nis']).isNotEmpty) 'NIS: ${toS(b['nis'])}',
    if (toS(b['ai']).isNotEmpty) 'AI: ${toS(b['ai'])}',
  ];
  for (final line in bids) {
    yl += g.put(line, xl, yl, colL, size: 19, bold: true, align: TextAlign.left, dir: TextDirection.ltr) + 1;
  }
  final boxBottom = math.max(yr, yl) + 14;
  g.stroke(_m, boxTop, _inner, boxBottom - boxTop, r: 14, t: 2);
  top = boxBottom + 12;

  // المرجع: وصولات التسليم
  final refs = inv.receipts;
  if (refs.isNotEmpty) {
    final shown = refs.length > 12 ? '${refs.take(12).join(' , ')} … (+${refs.length - 12})' : refs.join(' , ');
    top += g.put('وصولات التسليم / Bons de livraison : $shown', _m, top, _inner, size: 18, color: _gray, maxLines: 2) + 6;
  }
  return top + 6;
}

/// الصفحات التالية: ترويسة مختصرة
double _headerNext(_Pg g, OInvoice inv) {
  final s = inv.seller;
  final sellerName = toS(s['name']).isEmpty ? 'شركتي' : toS(s['name']);
  var y = _m;
  g.put(sellerName, _pw - _m - 640, y, 640, size: 30, bold: true);
  g.put('فاتورة N° ${inv.no} — تابع', _m, y + 6, 520, size: 24, bold: true, align: TextAlign.left, dir: TextDirection.ltr);
  y += 50;
  g.put('العميل: ${toS(inv.buyer['name'])}', _m, y, _inner, size: 20, color: _gray, maxLines: 1);
  y += 32;
  g.hline(_m, _pw - _m, y, t: 2, c: _ink);
  return y + 16;
}

// ───────────────────────── الجدول ─────────────────────────
void _tableHead(_Pg g) {
  g.fill(_m, g.y, _inner, _thH, _ink, r: 10);
  final ty = g.y + 6;
  const sz = 16.5;
  g.put('#', _xIdx, ty + 8, _wIdx, size: 20, bold: true, color: _paper, align: TextAlign.center, dir: TextDirection.ltr);
  g.put('الصنف\nDésignation', _xName + 8, ty, _wName - 16, size: sz, bold: true, color: _paper);
  g.put('الكمية\nQté', _xQty, ty, _wQty, size: sz, bold: true, color: _paper, align: TextAlign.center);
  g.put('سعر الوحدة HT\nP.U. HT', _xPu, ty, _wPu, size: sz, bold: true, color: _paper, align: TextAlign.center);
  g.put('TVA\n%', _xTva, ty, _wTva, size: sz, bold: true, color: _paper, align: TextAlign.center);
  g.put('المبلغ HT\nMontant HT', _xAmt, ty, _wAmt, size: sz, bold: true, color: _paper, align: TextAlign.center);
  g.y += _thH;
}

void _row(_Pg g, Map<String, dynamic> l, int n, bool zebra) {
  if (zebra) g.fill(_m, g.y, _inner, _rowH, _zebra, r: 6);
  final ty = g.y + 6;
  final rate = toD(l['rate']);
  final qty = toD(l['qty']);
  final unit = toS(l['unit']);
  final puHt = toD(l['price']) / (1 + rate / 100);
  g.put('$n', _xIdx, ty, _wIdx, size: 19, bold: true, align: TextAlign.center, dir: TextDirection.ltr);
  g.put(toS(l['name']), _xName + 8, ty, _wName - 16, size: 21, bold: true, maxLines: 1);
  g.put(unit.isEmpty ? qtyStr(qty) : '${qtyStr(qty)} $unit', _xQty, ty, _wQty, size: 20, bold: true, align: TextAlign.center, maxLines: 1);
  g.put(_m2(puHt), _xPu, ty, _wPu - 14, size: 20, align: TextAlign.right, dir: TextDirection.ltr);
  g.put('${qtyStr(rate)}%', _xTva, ty, _wTva, size: 20, align: TextAlign.center, dir: TextDirection.ltr);
  g.put(_m2(toD(l['ht'])), _xAmt, ty, _wAmt - 14, size: 21, bold: true, align: TextAlign.right, dir: TextDirection.ltr);
  g.y += _rowH;
}

// ───────────────────────── المجاميع والتوقيع ─────────────────────────
void _totals(_Pg g, OInvoice inv) {
  final top = g.y + 8;
  g.hline(_m, _pw - _m, top, t: 2, c: _ink);
  const lw = 500.0; // عمود المجاميع (يسار)
  var y = top + 16;

  void kv(String label, String value, {bool bold = false}) {
    g.put(label, _m + 210, y + 4, lw - 210 - 10, size: 19, bold: bold);
    g.put(value, _m + 10, y + 4, 190, size: 20, bold: true, align: TextAlign.left, dir: TextDirection.ltr);
    y += 40;
    g.hline(_m, _m + lw, y, t: 1);
  }

  kv('المجموع خارج الضريبة · Total HT', _m2(inv.ht));
  for (final t in inv.tvaRows) {
    kv('TVA ${qtyStr(toD(t['rate']))}%  ·  وعاء ${_m2(toD(t['base']))}', _m2(toD(t['tva'])));
  }
  y += 10;
  g.fill(_m, y, lw, 70, _ink, r: 12);
  g.put('الإجمالي TTC', _m + 270, y + 18, lw - 270 - 16, size: 23, bold: true, color: _paper);
  g.put('${_m2(inv.ttc)} ${inv.currency}', _m + 14, y + 16, 250, size: 27, bold: true, color: _paper, align: TextAlign.left, dir: TextDirection.ltr);
  y += 70;

  // يمين: شروط الدفع والحساب البنكي والملاحظة
  const rx = _m + lw + 36;
  const rw = _inner - lw - 36;
  var y2 = top + 16;
  if (inv.terms.isNotEmpty) {
    y2 += g.put('شروط الدفع / Conditions de paiement', rx, y2, rw, size: 17, bold: true, color: _gray) + 2;
    y2 += g.put(inv.terms, rx, y2, rw, size: 20, maxLines: 4) + 10;
  }
  if (inv.dueTs > 0) {
    y2 += g.put('تاريخ الاستحقاق / Échéance : ${_date(inv.dueTs)}', rx, y2, rw, size: 20, bold: true) + 10;
  }
  if (inv.rib.isNotEmpty) {
    y2 += g.put('الحساب البنكي / RIB', rx, y2, rw, size: 17, bold: true, color: _gray) + 2;
    y2 += g.put(inv.rib, rx, y2, rw, size: 20, bold: true, align: TextAlign.right, dir: TextDirection.ltr, maxLines: 2) + 10;
  }
  if (inv.note.isNotEmpty) {
    y2 += g.put('ملاحظة / Note', rx, y2, rw, size: 17, bold: true, color: _gray) + 2;
    y2 += g.put(inv.note, rx, y2, rw, size: 20, maxLines: 3) + 10;
  }

  // خانتا التوقيع
  final sigTop = math.max(y, y2) + 26;
  const sigH = 118.0;
  const sigW = (_inner - 28) / 2;
  g.stroke(_pw - _m - sigW, sigTop, sigW, sigH, r: 12, t: 1.6);
  g.stroke(_m, sigTop, sigW, sigH, r: 12, t: 1.6);
  g.put('ختم وتوقيع البائع · Cachet et signature', _pw - _m - sigW + 12, sigTop + 10, sigW - 24, size: 17, bold: true, color: _gray);
  g.put('إمضاء العميل · Signature du client', _m + 12, sigTop + 10, sigW - 24, size: 17, bold: true, color: _gray);
  g.y = sigTop + sigH;
}

// ───────────────────────── التقسيم إلى صفحات ─────────────────────────
class _Plan {
  _Plan(this.ranges);
  final List<List<int>> ranges; // [من، إلى) لكل صفحة
}

_Plan _plan(OInvoice inv) {
  final n = inv.lines.length;
  final g1 = _Pg(null);
  final start1 = _headerFirst(g1, inv);
  final g2 = _Pg(null);
  final start2 = _headerNext(g2, inv);
  final cap1 = math.max(1, ((_ph - _m - _footH - (start1 + _thH)) / _rowH).floor());
  final cap2 = math.max(1, ((_ph - _m - _footH - (start2 + _thH)) / _rowH).floor());
  final gt = _Pg(null);
  _totals(gt, inv);
  final totalsH = gt.y + 24;

  final ranges = <List<int>>[];
  var idx = 0;
  while (true) {
    final cap = ranges.isEmpty ? cap1 : cap2;
    final end = math.min(n, idx + cap);
    ranges.add(<int>[idx, end]);
    idx = end;
    if (idx >= n) break;
  }
  final lastCap = ranges.length == 1 ? cap1 : cap2;
  final used = ranges.last[1] - ranges.last[0];
  final free = (lastCap - used) * _rowH;
  if (free < totalsH) ranges.add(<int>[n, n]);
  return _Plan(ranges);
}

void _drawPage(_Pg g, OInvoice inv, _Plan plan, int i) {
  g.y = _m;
  g.y = i == 0 ? _headerFirst(g, inv) : _headerNext(g, inv);
  _tableHead(g);
  final r = plan.ranges[i];
  final lines = inv.lines;
  for (var k = r[0]; k < r[1]; k++) {
    _row(g, lines[k], k + 1, (k - r[0]).isOdd);
  }
  if (i == plan.ranges.length - 1) _totals(g, inv);
  g.put('صفحة ${i + 1} / ${plan.ranges.length}', _m, _ph - _m - 26, _inner, size: 17, color: _gray, align: TextAlign.center);
  if (inv.isVoid && g.canvas != null) {
    final c = g.canvas!;
    c.save();
    c.translate(_pw / 2, _ph / 2);
    c.rotate(-0.6);
    final p = TextPainter(
      text: TextSpan(text: 'ملغاة · ANNULÉE', style: tx(150, w: FontWeight.w800, c: const Color(0x33B00020))),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    );
    p.layout(minWidth: 1100, maxWidth: 1100);
    p.paint(c, Offset(-550, -p.height / 2));
    c.restore();
  }
}

Future<void> _fonts() async {
  try {
    await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 5));
  } catch (_) {
    // بلا إنترنت: يُستعمل الخط الاحتياطي
  }
}

/// يرسم كل صفحات الفاتورة صورًا.
Future<List<ui.Image>> renderInvoice(OInvoice inv) async {
  // تمرير تجريبي يطلب الخطوط ثم ننتظرها قبل القياس الفعلي
  final warm = _Pg(null);
  _headerFirst(warm, inv);
  _headerNext(warm, inv);
  _totals(warm, inv);
  await _fonts();
  final plan = _plan(inv);
  final out = <ui.Image>[];
  for (var i = 0; i < plan.ranges.length; i++) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, _pw, _ph));
    canvas.drawRect(const Rect.fromLTWH(0, 0, _pw, _ph), Paint()..color = _paper);
    _drawPage(_Pg(canvas), inv, plan, i);
    out.add(await rec.endRecording().toImage(_pw.toInt(), _ph.toInt()));
  }
  return out;
}

Future<List<Uint8List>> invoicePngs(OInvoice inv) async {
  final imgs = await renderInvoice(inv);
  final out = <Uint8List>[];
  for (final im in imgs) {
    final bd = await im.toByteData(format: ui.ImageByteFormat.png);
    out.add(bd!.buffer.asUint8List());
  }
  return out;
}

Future<Uint8List> invoicePdf(OInvoice inv) async {
  final imgs = await renderInvoice(inv);
  final pages = <PdfPageImg>[];
  for (final im in imgs) {
    final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
    pages.add(PdfPageImg(bd!.buffer.asUint8List(), im.width, im.height));
  }
  return pdfFromImages(pages);
}
