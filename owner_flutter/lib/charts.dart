import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dash.dart';
import 'theme.dart';

// ─────────────────────────────────────────────────────────────────────────
// رسوم لوحة العمليات (CustomPainter بلا حزم خارجية).
// كل الرسوم: LTR دائمًا، تظهر بحركة واحدة (700ms)، وتتحمّل بيانات فارغة/أصفار/نقطة واحدة.
// ─────────────────────────────────────────────────────────────────────────

const Duration _kReveal = Duration(milliseconds: 700);

/// 12K / 3.4M — تنسيق مضغوط للأرقام الكبيرة (أرقام لاتينية).
String fmtCompact(num v) {
  final d = v.toDouble();
  if (d.isNaN || d.isInfinite) return '0';
  final a = d.abs();
  final sign = d < 0 ? '-' : '';
  if (a >= 999500000) return '$sign${_one(a / 1e9)}B';
  if (a >= 999500) return '$sign${_one(a / 1e6)}M';
  if (a >= 1000) return '$sign${_one(a / 1e3)}K';
  if (a >= 100 || a == a.roundToDouble()) return '$sign${a.round()}';
  return '$sign${a.toStringAsFixed(1)}';
}

String _one(double x) {
  final s = x.toStringAsFixed(x >= 100 ? 0 : 1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// يحصر القيمة في [0..1] (NaN → 0).
double clamp01(double v) => v.isNaN ? 0.0 : (v < 0 ? 0.0 : (v > 1 ? 1.0 : v));

double _fin(double v) => (v.isNaN || v.isInfinite) ? 0.0 : v;

List<double> _clean(List<double> v, {bool nonNeg = true}) {
  return <double>[
    for (final x in v) (nonNeg && (x.isNaN || x < 0)) ? 0.0 : _fin(x),
  ];
}

double _maxOf(List<double> v) {
  var m = 0.0;
  for (final x in v) {
    if (x > m) m = x;
  }
  return m;
}

/// سقف «جميل» للمحور (1 / 2 / 2.5 / 5 / 10 × قوة عشرة).
double _niceMax(double m) {
  if (m.isNaN || m.isInfinite || m <= 0) return 1.0;
  final e = math.pow(10, (math.log(m) / math.ln10).floor()).toDouble();
  final f = m / e;
  final double nf = f <= 1 ? 1.0 : (f <= 2 ? 2.0 : (f <= 2.5 ? 2.5 : (f <= 5 ? 5.0 : 10.0)));
  return nf * e;
}

double _cl(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

/// منحنى Catmull-Rom ناعم يمرّ بكل النقاط (مع حصر التحكّم رأسيًا حتى لا يتجاوز الإطار).
Path _smoothPath(List<Offset> p, double minY, double maxY) {
  final path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p[0].dx, p[0].dy);
  for (var i = 0; i < p.length - 1; i++) {
    final p0 = i == 0 ? p[0] : p[i - 1];
    final p1 = p[i];
    final p2 = p[i + 1];
    final p3 = (i + 2 < p.length) ? p[i + 2] : p[i + 1];
    final c1y = _cl(p1.dy + (p2.dy - p0.dy) / 6, minY, maxY);
    final c2y = _cl(p2.dy - (p3.dy - p1.dy) / 6, minY, maxY);
    path.cubicTo(p1.dx + (p2.dx - p0.dx) / 6, c1y, p2.dx - (p3.dx - p1.dx) / 6, c2y, p2.dx, p2.dy);
  }
  return path;
}

void _dashed(Canvas canvas, Path path, Paint paint, {double dash = 5, double gap = 4}) {
  for (final m in path.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      final e = d + dash < m.length ? d + dash : m.length;
      canvas.drawPath(m.extractPath(d, e), paint);
      d += dash + gap;
    }
  }
}

/// يرسم نصًا؛ align: -1 يبدأ عند x، 0 يتوسّط x، 1 ينتهي عند x. limit = عرض اللوحة لمنع الخروج.
void _drawText(Canvas canvas, String s, Offset at, TextStyle style, {double maxWidth = 160, int align = 0, double? limit}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  var dx = align == 0 ? at.dx - tp.width / 2 : (align > 0 ? at.dx - tp.width : at.dx);
  if (limit != null && dx > limit - tp.width) dx = limit - tp.width;
  if (dx < 0) dx = 0;
  tp.paint(canvas, Offset(dx, at.dy));
  tp.dispose();
}

int _labelSkip(List<String> labels, double slotW) {
  var maxLen = 1;
  for (final l in labels) {
    if (l.length > maxLen) maxLen = l.length;
  }
  if (slotW <= 0) return 1;
  final k = ((maxLen * 6.0 + 10.0) / slotW).ceil();
  return k < 1 ? 1 : k;
}

void _gridLines(Canvas canvas, Rect plot, int n) {
  final p = Paint()
    ..color = Colors.white.withValues(alpha: 0.06)
    ..strokeWidth = 1;
  for (var i = 0; i <= n; i++) {
    final y = plot.top + plot.height * i / n;
    canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), p);
  }
}

/// أعمدة بقمّة مدوّرة.
RRect _topRound(Rect r, double rad) => RRect.fromRectAndCorners(r, topLeft: Radius.circular(rad), topRight: Radius.circular(rad));

/// عمود «شبح» مخطّط بخطوط مائلة (للمقارنة مع الأمس).
void _hatchBar(Canvas canvas, Rect r, double rad, Color c) {
  if (r.height < 1 || r.width < 1) return;
  final rr = _topRound(r, rad);
  canvas.drawRRect(rr, Paint()..color = c.withValues(alpha: 0.07));
  canvas.save();
  canvas.clipRRect(rr);
  final p = Paint()
    ..color = c.withValues(alpha: 0.38)
    ..strokeWidth = 1.2
    ..style = PaintingStyle.stroke;
  var x = r.left - r.height;
  while (x < r.right) {
    canvas.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), p);
    x += 4.5;
  }
  canvas.restore();
  canvas.drawRRect(
    rr.deflate(0.5),
    Paint()
      ..color = c.withValues(alpha: 0.30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1,
  );
}

/// غلاف الحركة: LTR + مدّ 0→1 مرة واحدة عند الظهور.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.draw});
  final Widget Function(double t) draw;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: _kReveal,
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => draw(t),
      ),
    );
  }
}

// ─────────────────────────────── Sparkline ───────────────────────────────

/// خط صغير ناعم مع تعبئة اختيارية (يحتاج عرضًا محدودًا من الأب).
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, this.color, this.height = 36, this.fill = true});
  final List<double> values;
  final Color? color;
  final double height;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: _Reveal(draw: (t) => CustomPaint(size: Size.infinite, painter: _SparkPainter(v: values, color: c, fill: fill, t: t))),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.v, required this.color, required this.fill, required this.t});
  final List<double> v;
  final Color color;
  final bool fill;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 12 || size.height <= 8) return;
    final vals = _clean(v, nonNeg: false);
    const padY = 4.0;
    const padX = 4.0;
    final top = padY;
    final bottom = size.height - padY;
    if (vals.isEmpty) {
      canvas.drawLine(
        Offset(padX, size.height / 2),
        Offset(size.width - padX, size.height / 2),
        Paint()
          ..color = color.withValues(alpha: 0.25)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
      return;
    }
    final pts = vals.length == 1 ? <double>[vals[0], vals[0]] : vals;
    var lo = pts[0];
    var hi = pts[0];
    for (final x in pts) {
      if (x < lo) lo = x;
      if (x > hi) hi = x;
    }
    final span = hi - lo;
    final n = pts.length;
    final dx = (size.width - padX * 2) / (n - 1);
    final off = <Offset>[
      for (var i = 0; i < n; i++) Offset(padX + i * dx, span < 1e-9 ? (top + bottom) / 2 : bottom - (pts[i] - lo) / span * (bottom - top)),
    ];
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    final line = _smoothPath(off, top, bottom);
    if (fill) {
      final area = Path.from(line)
        ..lineTo(off.last.dx, size.height)
        ..lineTo(off.first.dx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[color.withValues(alpha: 0.32), color.withValues(alpha: 0.0)],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(off.last, 3, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => true;
}

// ─────────────────────────────── AreaChart ───────────────────────────────

/// مخطّط مساحي: الفترة الحالية (خط ناعم + تدرّج) مقابل السابقة (خط متقطّع).
class AreaChart extends StatelessWidget {
  const AreaChart({super.key, required this.a, this.b, this.labels = const <String>[], this.color, this.height = 180});
  final List<double> a;
  final List<double>? b;
  final List<String> labels;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.purple;
    final axis = tx(10, c: C.dim);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: _Reveal(draw: (t) => CustomPaint(size: Size.infinite, painter: _AreaPainter(a: a, b: b, labels: labels, color: c, axis: axis, t: t))),
    );
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter({required this.a, required this.b, required this.labels, required this.color, required this.axis, required this.t});
  final List<double> a;
  final List<double>? b;
  final List<String> labels;
  final Color color;
  final TextStyle axis;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final aa = _clean(a);
    final bs = b;
    final bb = bs == null ? <double>[] : _clean(bs);
    final plot = Rect.fromLTRB(36, 10, size.width - 12, size.height - (labels.isEmpty ? 8 : 24));
    if (plot.width <= 8 || plot.height <= 8) return;
    final n = math.max(aa.length, bb.length);
    final top = _niceMax(math.max(_maxOf(aa), _maxOf(bb)));
    final ticks = plot.height < 90 ? 2 : 4;
    _gridLines(canvas, plot, ticks);
    for (var i = 0; i <= ticks; i++) {
      final y = plot.top + plot.height * i / ticks;
      _drawText(canvas, fmtCompact(top * (1 - i / ticks)), Offset(plot.left - 8, y - 6), axis, align: 1, maxWidth: 34);
    }
    double xAt(int i) => n <= 1 ? plot.center.dx : plot.left + plot.width * i / (n - 1);
    double yAt(double v) => plot.bottom - (v / top) * plot.height;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, plot.left + (size.width - plot.left) * t, size.height));
    if (bb.length >= 2) {
      final pb = <Offset>[for (var i = 0; i < bb.length; i++) Offset(xAt(i), yAt(bb[i]))];
      _dashed(
        canvas,
        _smoothPath(pb, plot.top, plot.bottom),
        Paint()
          ..color = C.dim.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
    if (aa.length >= 2) {
      final pa = <Offset>[for (var i = 0; i < aa.length; i++) Offset(xAt(i), yAt(aa[i]))];
      final line = _smoothPath(pa, plot.top, plot.bottom);
      final area = Path.from(line)
        ..lineTo(pa.last.dx, plot.bottom)
        ..lineTo(pa.first.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[color.withValues(alpha: 0.30), color.withValues(alpha: 0.0)],
          ).createShader(plot),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (aa.isNotEmpty) {
      final p = Offset(xAt(aa.length - 1), yAt(aa.last));
      canvas.drawCircle(p, 9, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawCircle(p, 4.5, Paint()..color = C.bg);
      canvas.drawCircle(
        p,
        4.5,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }
    canvas.restore();

    if (labels.isNotEmpty && n > 0) {
      final slot = n == 1 ? plot.width : plot.width / (n - 1);
      final skip = _labelSkip(labels, slot);
      for (var i = 0; i < n && i < labels.length; i += skip) {
        _drawText(canvas, labels[i], Offset(xAt(i), plot.bottom + 7), axis, maxWidth: 64, limit: size.width);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AreaPainter old) => true;
}

// ─────────────────────────────── BarsChart ───────────────────────────────

/// أعمدة بقمّة مدوّرة؛ compare = أعمدة «شبح» مخطّطة خلف الأعمدة (مثل أمس).
class BarsChart extends StatelessWidget {
  const BarsChart({super.key, required this.values, this.compare, this.labels = const <String>[], this.color, this.highlight, this.height = 160});
  final List<double> values;
  final List<double>? compare;
  final List<String> labels;
  final Color? color;
  final int? highlight;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.info;
    final axis = tx(10, c: C.dim);
    final val = tx(10.5, w: FontWeight.w700, c: C.text);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: _Reveal(
        draw: (t) => CustomPaint(
          size: Size.infinite,
          painter: _BarsPainter(v: values, cmp: compare, labels: labels, color: c, hl: highlight, axis: axis, valStyle: val, t: t),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({required this.v, required this.cmp, required this.labels, required this.color, required this.hl, required this.axis, required this.valStyle, required this.t});
  final List<double> v;
  final List<double>? cmp;
  final List<String> labels;
  final Color color;
  final int? hl;
  final TextStyle axis;
  final TextStyle valStyle;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final vals = _clean(v);
    final cs = cmp;
    final cm = cs == null ? <double>[] : _clean(cs);
    final plot = Rect.fromLTRB(2, 18, size.width - 2, size.height - (labels.isEmpty ? 4 : 20));
    if (plot.width <= 8 || plot.height <= 8) return;
    _gridLines(canvas, plot, 3);
    final n = math.max(vals.length, cm.length);
    if (n == 0) return;
    final mx = math.max(_maxOf(vals), _maxOf(cm));
    final top = mx <= 0 ? 1.0 : mx;
    final slot = plot.width / n;
    final barW = math.min(slot * 0.68, 22.0);
    final rad = math.min(barW / 2, 6.0);
    final ghostC = C.dim;
    for (var i = 0; i < n; i++) {
      final cx = plot.left + slot * (i + 0.5);
      if (i < cm.length && cm[i] > 0) {
        final gh = math.max(2.0, cm[i] / top * plot.height * t);
        _hatchBar(canvas, Rect.fromLTWH(cx - barW / 2, plot.bottom - gh, barW, gh), rad, ghostC);
      }
      if (i < vals.length) {
        final x = vals[i];
        final isHl = hl == null || hl == i;
        if (x <= 0) {
          canvas.drawRRect(_topRound(Rect.fromLTWH(cx - barW / 2, plot.bottom - 2, barW, 2), 1), Paint()..color = Colors.white.withValues(alpha: 0.10));
        } else {
          final h = math.max(2.0, x / top * plot.height * t);
          final r = Rect.fromLTWH(cx - barW / 2, plot.bottom - h, barW, h);
          // أسطوانة: جسم متدرّج أفقيًا + غطاء بيضاوي فاتح (شكل أعمدة لوحات الأساطيل).
          final body = isHl ? color : color.withValues(alpha: 0.45);
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(3)),
            Paint()
              ..shader = LinearGradient(
                colors: <Color>[color.withValues(alpha: isHl ? 0.55 : 0.25), body, color.withValues(alpha: isHl ? 0.55 : 0.25)],
              ).createShader(r),
          );
          canvas.drawOval(
            Rect.fromCenter(center: Offset(cx, r.top), width: barW, height: math.min(barW * 0.38, 8.0)),
            Paint()..color = Color.lerp(body, Colors.white, 0.28) ?? body,
          );
          if (hl != null && hl == i && t > 0.6) {
            _drawText(canvas, fmtCompact(x), Offset(cx, r.top - 15), valStyle, maxWidth: 60, limit: size.width);
          }
        }
      }
    }
    if (labels.isNotEmpty) {
      final skip = _labelSkip(labels, slot);
      for (var i = 0; i < n && i < labels.length; i += skip) {
        _drawText(canvas, labels[i], Offset(plot.left + slot * (i + 0.5), plot.bottom + 6), axis, maxWidth: 60, limit: size.width);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) => true;
}

// ─────────────────────────────── DonutChart ──────────────────────────────

/// دونات من Seg مع نص في المركز (استعمل SegLegend للوسيلة).
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.segs, this.centerTop, this.centerBottom, this.size = 140});
  final List<Seg> segs;
  final String? centerTop;
  final String? centerBottom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final stroke = size * 0.15;
    final top = centerTop;
    final bottom = centerBottom;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          _Reveal(draw: (t) => CustomPaint(size: Size(size, size), painter: _DonutPainter(segs: segs, stroke: stroke, t: t))),
          if (top != null || bottom != null)
            SizedBox(
              width: math.max(10.0, size - stroke * 2 - 14),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (top != null) Text(top, maxLines: 1, style: tx(size * 0.19, w: FontWeight.w700, h: 1.15)),
                    if (bottom != null) Text(bottom, maxLines: 1, style: tx(math.max(10.0, size * 0.085), c: C.dim, h: 1.2)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.segs, required this.stroke, required this.t});
  final List<Seg> segs;
  final double stroke;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = (math.min(size.width, size.height) - stroke) / 2;
    if (r <= 2) return;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Colors.white.withValues(alpha: 0.06),
    );
    var total = 0.0;
    var cnt = 0;
    for (final s in segs) {
      final x = _fin(s.value);
      if (x > 0) {
        total += x;
        cnt++;
      }
    }
    if (total <= 0) return;
    final rect = Rect.fromCircle(center: c, radius: r);
    final gapA = cnt > 1 ? 0.05 : 0.0;
    final endA = -math.pi / 2 + 2 * math.pi * t;
    var a0 = -math.pi / 2;
    for (final s in segs) {
      final x = _fin(s.value);
      if (x <= 0) continue;
      final full = x / total * 2 * math.pi;
      final sw = math.max(0.0, full - gapA);
      final from = a0 + gapA / 2;
      final vis = math.min(from + sw, endA) - from;
      if (vis > 0.002) {
        canvas.drawArc(
          rect,
          from,
          vis,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt
            ..color = s.color,
        );
      }
      a0 += full;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

// ─────────────────────────────── RingGauge ───────────────────────────────

/// عدّاد حلقي: value بين 0 و1، مع label كبير وcaption صغير في المركز.
class RingGauge extends StatelessWidget {
  const RingGauge({super.key, required this.value, this.label, this.caption, this.color, this.size = 96});
  final double value;
  final String? label;
  final String? caption;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    final stroke = size * 0.12;
    final lab = label;
    final cap = caption;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          _Reveal(draw: (t) => CustomPaint(size: Size(size, size), painter: _RingPainter(value: clamp01(value), color: c, stroke: stroke, t: t))),
          if (lab != null || cap != null)
            SizedBox(
              width: math.max(10.0, size - stroke * 2 - 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (lab != null) Text(lab, maxLines: 1, style: tx(size * 0.22, w: FontWeight.w700, h: 1.15)),
                    if (cap != null) Text(cap, maxLines: 1, style: tx(math.max(9.0, size * 0.1), c: C.dim, h: 1.2)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.stroke, required this.t});
  final double value;
  final Color color;
  final double stroke;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = (math.min(size.width, size.height) - stroke) / 2;
    if (r <= 2) return;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Colors.white.withValues(alpha: 0.08),
    );
    if (value <= 0.005) return;
    final rect = Rect.fromCircle(center: c, radius: r);
    final sweep = 2 * math.pi * value * t;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.5),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => true;
}

// ─────────────────────────────── HistBars ────────────────────────────────

/// هستوغرام مصغّر (أعمدة صغيرة، واحد مميّز) للبطاقات الصغيرة.
class HistBars extends StatelessWidget {
  const HistBars({super.key, required this.values, this.labels = const <String>[], this.highlight, this.height = 70, this.color});
  final List<double> values;
  final List<String> labels;
  final int? highlight;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    final axis = tx(9, c: C.dim);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: _Reveal(draw: (t) => CustomPaint(size: Size.infinite, painter: _HistPainter(v: values, labels: labels, color: c, hl: highlight, axis: axis, t: t))),
    );
  }
}

class _HistPainter extends CustomPainter {
  _HistPainter({required this.v, required this.labels, required this.color, required this.hl, required this.axis, required this.t});
  final List<double> v;
  final List<String> labels;
  final Color color;
  final int? hl;
  final TextStyle axis;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final vals = _clean(v);
    if (vals.isEmpty) return;
    final plot = Rect.fromLTRB(0, 2, size.width, size.height - (labels.isEmpty ? 0 : 14));
    if (plot.width <= 4 || plot.height <= 4) return;
    final mx = _maxOf(vals);
    final top = mx <= 0 ? 1.0 : mx;
    final n = vals.length;
    final slot = plot.width / n;
    final barW = math.max(2.0, math.min(slot * 0.66, 18.0));
    final rad = math.min(barW / 2, 4.0);
    for (var i = 0; i < n; i++) {
      final cx = plot.left + slot * (i + 0.5);
      final h = vals[i] <= 0 ? 2.0 : math.max(3.0, vals[i] / top * plot.height * t);
      final alpha = vals[i] <= 0 ? 0.12 : (hl == null ? 0.62 : (hl == i ? 1.0 : 0.28));
      canvas.drawRRect(_topRound(Rect.fromLTWH(cx - barW / 2, plot.bottom - h, barW, h), rad), Paint()..color = color.withValues(alpha: alpha));
    }
    if (labels.isNotEmpty) {
      final skip = _labelSkip(labels, slot);
      for (var i = 0; i < n && i < labels.length; i += skip) {
        _drawText(canvas, labels[i], Offset(plot.left + slot * (i + 0.5), plot.bottom + 3), axis, maxWidth: 40, limit: size.width);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HistPainter old) => true;
}

// ─────────────────────────────── HeatGrid ────────────────────────────────

/// شبكة حرارية (ساعة × يوم): الخلايا الضعيفة تميل للأحمر والقوية ليمونية (lowIsBad=false يعكس).
class HeatGrid extends StatelessWidget {
  const HeatGrid({super.key, required this.rows, required this.cols, required this.values, this.lowIsBad = true, this.cell = 34});
  final List<String> rows;
  final List<String> cols;
  final List<List<double>> values;
  final bool lowIsBad;
  final double cell;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty || cols.isEmpty || cell < 8) return const SizedBox.shrink();
    final lab = tx(10.5, c: C.dim);
    final numSt = tx(math.max(8.0, math.min(11.0, cell * 0.3)), w: FontWeight.w600, c: C.text);
    var lw = 30.0;
    for (final r in rows) {
      final rw = r.length * 6.5 + 12;
      if (rw > lw) lw = rw;
    }
    const headH = 22.0;
    final w = lw + cols.length * cell;
    final h = headH + rows.length * cell;
    final body = SizedBox(
      width: w,
      height: h,
      child: _Reveal(
        draw: (t) => CustomPaint(
          size: Size(w, h),
          painter: _HeatPainter(rows: rows, cols: cols, values: values, lowIsBad: lowIsBad, cell: cell, leftW: lw, headH: headH, label: lab, numStyle: numSt, t: t),
        ),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, cons) {
          if (cons.maxWidth.isFinite && w <= cons.maxWidth) return Center(child: body);
          return SingleChildScrollView(scrollDirection: Axis.horizontal, physics: const BouncingScrollPhysics(), child: body);
        },
      ),
    );
  }
}

class _HeatPainter extends CustomPainter {
  _HeatPainter({required this.rows, required this.cols, required this.values, required this.lowIsBad, required this.cell, required this.leftW, required this.headH, required this.label, required this.numStyle, required this.t});
  final List<String> rows;
  final List<String> cols;
  final List<List<double>> values;
  final bool lowIsBad;
  final double cell;
  final double leftW;
  final double headH;
  final TextStyle label;
  final TextStyle numStyle;
  final double t;

  static Color _tint(double good, double k) {
    if (good < 0.3) {
      final f = 1 - good / 0.3;
      return C.bad.withValues(alpha: (0.12 + 0.30 * f) * k);
    }
    final f = (good - 0.3) / 0.7;
    return C.lime.withValues(alpha: (0.10 + 0.82 * f) * k);
  }

  @override
  void paint(Canvas canvas, Size size) {
    var lo = double.infinity;
    var hi = -double.infinity;
    for (final row in values) {
      for (final x in row) {
        final f = _fin(x);
        if (f < lo) lo = f;
        if (f > hi) hi = f;
      }
    }
    final varied = lo.isFinite && hi.isFinite && hi - lo > 1e-9;
    final skip = _labelSkip(cols, cell);
    for (var c = 0; c < cols.length; c += skip) {
      _drawText(canvas, cols[c], Offset(leftW + cell * (c + 0.5), 3), label, maxWidth: cell * skip, limit: size.width);
    }
    const inset = 2.0;
    final rad = math.min(8.0, cell * 0.25);
    for (var r = 0; r < rows.length; r++) {
      final y0 = headH + r * cell;
      _drawText(canvas, rows[r], Offset(leftW - 8, y0 + cell / 2 - 7), label, align: 1, maxWidth: leftW - 8);
      for (var c = 0; c < cols.length; c++) {
        final raw = (r < values.length && c < values[r].length) ? _fin(values[r][c]) : 0.0;
        final rect = Rect.fromLTWH(leftW + c * cell + inset, y0 + inset, cell - inset * 2, cell - inset * 2);
        final rr = RRect.fromRectAndRadius(rect, Radius.circular(rad));
        var strong = false;
        if (varied) {
          final n = (raw - lo) / (hi - lo);
          final good = lowIsBad ? n : 1 - n;
          canvas.drawRRect(rr, Paint()..color = _tint(good, t));
          strong = good >= 0.3 && (0.10 + 0.82 * ((good - 0.3) / 0.7)) > 0.55;
        } else {
          canvas.drawRRect(rr, Paint()..color = Colors.white.withValues(alpha: 0.05 * t));
        }
        if (cell >= 28 && t > 0.85 && (raw != 0 || varied)) {
          final style = strong ? numStyle.copyWith(color: C.onBrand) : numStyle;
          _drawText(canvas, fmtCompact(raw), Offset(rect.center.dx, rect.center.dy - 6.5), style, maxWidth: cell);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeatPainter old) => true;
}
