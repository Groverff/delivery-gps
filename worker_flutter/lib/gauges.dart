import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'fx.dart';
import 'photo.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

// ─────────────────────────────────────────────────────────────────────────
// مكوّنات لوحة القيادة المشتركة بين التطبيقين: عدّاد قوسي، شريط حمولة،
// شبكة «تخطيط الحمولة» بخانات، وأزرار تبويب مجزّأة. كلها مكتوبة من الصفر.
// تحترم إعداد «تقليل الحركة» في النظام (تظهر مباشرة بلا أنيميشن).
// ─────────────────────────────────────────────────────────────────────────

Duration _dur(BuildContext context, int ms) => MediaQuery.of(context).disableAnimations ? Duration.zero : Duration(milliseconds: ms);

// ───────────────────── عدّاد قوسي ─────────────────────

/// عدّاد 270° بقوس ملوّن (اختياريًا متدرّج أخضر ← أصفر ← أحمر) وإبرة.
class ArcGauge extends StatelessWidget {
  const ArcGauge({
    super.key,
    required this.value,
    required this.max,
    required this.label,
    this.unit = '',
    this.size = 132,
    this.color,
    this.zones = false,
    this.needle = false,
    this.decimals = 0,
  });

  final double value;
  final double max;
  final String label;
  final String unit;
  final double size;
  final Color? color;
  final bool zones;
  final bool needle;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    final frac = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    final col = color ?? C.glow;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: frac),
        duration: _dur(context, 950),
        curve: Curves.easeOutCubic,
        builder: (context, f, _) {
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CustomPaint(size: Size.square(size), painter: _GaugePainter(frac: f, color: col, zones: zones, needle: needle)),
              Padding(
                padding: EdgeInsets.only(top: size * 0.06),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(value.toStringAsFixed(decimals), maxLines: 1, style: tx(size * 0.2, w: FontWeight.w800)),
                    if (unit.isNotEmpty) Text(unit, maxLines: 1, style: tx(size * 0.088, c: C.dim)),
                  ],
                ),
              ),
              Positioned(bottom: size * 0.015, child: Text(label, maxLines: 1, style: tx(size * 0.09, c: C.dim, w: FontWeight.w500))),
            ],
          );
        },
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.frac, required this.color, required this.zones, required this.needle});
  final double frac;
  final Color color;
  final bool zones;
  final bool needle;

  static const double _start = 3 * math.pi / 4;
  static const double _sweep = 3 * math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.075;
    final r = size.width * 0.42;
    final rect = Rect.fromCircle(center: c, radius: r);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = C.line;
    canvas.drawArc(rect, _start, _sweep, false, track);

    if (frac > 0.002) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      if (zones) {
        p.shader = const SweepGradient(startAngle: 0, endAngle: _sweep, colors: <Color>[C.ok, C.warn, C.bad], transform: GradientRotation(_start)).createShader(rect);
      } else {
        p.color = color;
      }
      canvas.drawArc(rect, _start, _sweep * frac, false, p);
    }

    final tick = Paint()
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = C.faint;
    for (var i = 0; i <= 10; i++) {
      final a = _start + _sweep * i / 10;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * (r - stroke * 1.0), c + d * (r - stroke * (i % 5 == 0 ? 1.7 : 1.4)), tick);
    }

    if (needle) {
      final a = _start + _sweep * frac;
      final d = Offset(math.cos(a), math.sin(a));
      final np = Paint()
        ..strokeWidth = size.width * 0.02
        ..strokeCap = StrokeCap.round
        ..color = C.text;
      canvas.drawLine(c, c + d * (r - stroke * 2.0), np);
      canvas.drawCircle(c, stroke * 0.55, Paint()..color = C.text);
      canvas.drawCircle(c, stroke * 0.22, Paint()..color = C.bg);
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter o) => o.frac != frac || o.color != color || o.zones != zones || o.needle != needle;
}

// ───────────────────── شريط الحمولة ─────────────────────

class LoadSeg {
  const LoadSeg(this.value, this.color);
  final double value;
  final Color color;
}

/// شريط مجزّأ يُظهر حصة كل صنف من حمولة السيارة (ينمو عند الظهور).
class LoadBar extends StatelessWidget {
  const LoadBar({super.key, required this.segs, this.height = 12});
  final List<LoadSeg> segs;
  final double height;

  @override
  Widget build(BuildContext context) {
    final list = segs.where((s) => s.value > 0).toList();
    if (list.isEmpty) {
      return Container(height: height, decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(height)));
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: _dur(context, 800),
      curve: Curves.easeOutCubic,
      builder: (context, f, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: Container(
            height: height,
            color: C.line,
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: f,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < list.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(flex: math.max(1, (list[i].value * 1000).round()), child: Container(color: list[i].color)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────── تخطيط الحمولة ─────────────────────

class CargoSlot {
  const CargoSlot({required this.name, required this.qty, this.unit = '', this.photo = '', this.note = ''});
  final String name;
  final double qty;
  final String unit;
  final String photo;
  final String note;
}

/// شبكة خانات: كل صنف في السيارة خانة بصورته وكميته وشريط امتلاء وحالته (نفد / قارب النفاد).
class CargoGrid extends StatelessWidget {
  const CargoGrid({super.key, required this.slots, this.onTap, this.lowAt = 3});
  final List<CargoSlot> slots;
  final void Function(int index)? onTap;
  final double lowAt;

  @override
  Widget build(BuildContext context) {
    var peak = 0.0;
    for (final s in slots) {
      if (s.qty > peak) peak = s.qty;
    }
    if (peak <= 0) peak = 1;
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 520 ? 3 : 2;
        const gap = 8.0;
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (var i = 0; i < slots.length; i++)
              SizedBox(
                width: w,
                child: Stagger(index: i, step: 40, child: _tile(context, slots[i], peak, i)),
              ),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, CargoSlot s, double peak, int i) {
    final Color col;
    final String chip;
    if (s.qty <= 0) {
      col = C.bad;
      chip = 'نفد';
    } else if (s.qty <= lowAt) {
      col = C.warn;
      chip = 'قارب النفاد';
    } else {
      col = C.ok;
      chip = '';
    }
    final frac = (s.qty / peak).clamp(0.0, 1.0).toDouble();
    return Pressable(
      onTap: onTap == null ? null : () => onTap!(i),
      scale: 0.97,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: chip.isEmpty ? C.line : col.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                PhotoThumb(path: s.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: 36, radius: 11),
                const Spacer(),
                if (chip.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: col.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(9)),
                    child: Text(chip, style: tx(10, c: col, w: FontWeight.w700)),
                  )
                else
                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.ok, shape: BoxShape.circle)),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(12.5, w: FontWeight.w600, h: 1.25)),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(qtyStr(s.qty < 0 ? 0 : s.qty), style: tx(21, w: FontWeight.w800, c: s.qty <= 0 ? C.faint : C.text)),
                const SizedBox(width: 4),
                Flexible(child: Text(s.unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11, c: C.dim))),
              ],
            ),
            const SizedBox(height: 7),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: frac),
              duration: _dur(context, 800),
              curve: Curves.easeOutCubic,
              builder: (context, f, _) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 5,
                    color: C.line,
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(widthFactor: f, child: Container(color: col)),
                  ),
                );
              },
            ),
            if (s.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(s.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.glow, w: FontWeight.w600))),
          ],
        ),
      ),
    );
  }
}

// ───────────────────── تبويبات مجزّأة ─────────────────────

/// تبويبات بخط سفلي (مع شارة عدد اختيارية) — ارتفاع 44 على الأقل لسهولة اللمس.
class SegTabs extends StatelessWidget {
  const SegTabs({super.key, required this.labels, required this.index, required this.onChanged, this.icons, this.counts});
  final List<String> labels;
  final int index;
  final void Function(int) onChanged;
  final List<IconData>? icons;
  final List<int>? counts;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Pressable(
                onTap: () {
                  if (i != index) onChanged(i);
                },
                scale: 0.98,
                child: AnimatedContainer(
                  duration: _dur(context, 220),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: i == index ? C.violetL : Colors.transparent, width: 2))),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (icons != null && i < icons!.length) ...<Widget>[Icon(icons![i], size: 15, color: i == index ? C.violetL : C.dim), const SizedBox(width: 5)],
                      Flexible(child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(12.5, w: i == index ? FontWeight.w700 : FontWeight.w500, c: i == index ? C.text : C.dim))),
                      if (counts != null && i < counts!.length && counts![i] > 0) ...<Widget>[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: i == index ? C.violet.withValues(alpha: 0.2) : C.surface3, borderRadius: BorderRadius.circular(8)),
                          child: Text('${counts![i]}', style: tx(10.5, w: FontWeight.w700, c: i == index ? C.violetL : C.dim)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
