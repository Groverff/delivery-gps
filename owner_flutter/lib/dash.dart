import 'package:flutter/material.dart';

import 'aurora.dart';
import 'charts.dart';
import 'theme.dart';
import 'widgets.dart';

// ─────────────────────────────────────────────────────────────────────────
// مكوّنات لوحة العمليات (بطاقات، أرقام كبيرة، شارات، رقائق تصفية).
// الرسوم البيانية في charts.dart. كلها تعمل بالعربية (RTL) دون حزم خارجية.
// ─────────────────────────────────────────────────────────────────────────

/// شريحة بيانات (اسم، قيمة، لون) تُستعمل في الأشرطة والدونات.
class Seg {
  const Seg(this.label, this.value, this.color);
  final String label;
  final double value;
  final Color color;
}

/// بطاقة سطح فحمية بحدّ رفيع وزوايا مستديرة؛ glow = توهّج بنفسجي خفيف،
/// وedge = حدّ متدرّج حول البطاقة (تعبئة الحدّ بلوّن مضيء والداخل سطح داكن).
class DCard extends StatelessWidget {
  const DCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.glow = false, this.radius = 24, this.color, this.edge});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool glow;
  final double radius;
  final Color? color;
  final Color? edge;

  @override
  Widget build(BuildContext context) {
    final Widget box;
    if (edge != null) {
      box = Container(
        padding: const EdgeInsets.all(1.3),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[edge!.withValues(alpha: 0.85), edge!.withValues(alpha: 0.08)]),
          borderRadius: BorderRadius.circular(radius + 1.3),
          boxShadow: <BoxShadow>[BoxShadow(color: edge!.withValues(alpha: 0.22), blurRadius: 26, spreadRadius: -8)],
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: color ?? C.surface,
            gradient: color == null ? const LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: <Color>[Color(0xFF191E2B), Color(0xFF10131C)],
            ) : null,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: child,
        ),
      );
    } else {
      box = Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? C.surface,
          gradient: color == null ? const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: <Color>[Color(0xFF191E2B), Color(0xFF10131C)],
          ) : null,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: glow ? C.violet.withValues(alpha: 0.38) : C.line),
          boxShadow: glow ? <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.14), blurRadius: 30, spreadRadius: -8)] : <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, 7))],
        ),
        child: child,
      );
    }
    if (onTap == null) return box;
    return Pressable(onTap: onTap, scale: 0.985, child: box);
  }
}

/// تسمية صغيرة خافتة فوق الأرقام.
class DLabel extends StatelessWidget {
  const DLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: color ?? C.dim, w: FontWeight.w500));
}

/// رقم كبير غامق مع وحدة صغيرة بجانبه.
class DBig extends StatelessWidget {
  const DBig(this.value, {super.key, this.unit, this.color, this.size = 30});
  final String value;
  final String? unit;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.text;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(text: value, style: tx(size, w: FontWeight.w700, c: c, h: 1.1)),
            if (unit != null && unit!.isNotEmpty) TextSpan(text: '  $unit', style: tx(size * 0.42, w: FontWeight.w500, c: c.withValues(alpha: 0.65))),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// شارة تغيّر نسبي: ▲/▼ مع نسبة. invert = الانخفاض أفضل (مثل زمن التوصيل).
class DeltaChip extends StatelessWidget {
  const DeltaChip({super.key, required this.pct, this.invert = false, this.onBrand = false});
  final double pct;
  final bool invert;
  final bool onBrand;

  @override
  Widget build(BuildContext context) {
    final p = (pct.isNaN || pct.isInfinite) ? 0.0 : pct;
    final flat = p.abs() < 0.05;
    final good = invert ? p < 0 : p > 0;
    final col = onBrand ? C.onBrand : (flat ? C.dim : (good ? C.ok : C.bad));
    final bg = onBrand ? C.onBrand.withValues(alpha: 0.12) : col.withValues(alpha: 0.14);
    final a = p.abs();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!flat) Icon(p > 0 ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, size: 18, color: col),
          Text('${a.toStringAsFixed(a >= 10 ? 0 : 1)}%', textDirection: TextDirection.ltr, style: tx(11.5, c: col, w: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// رقم صغير مع عنوانه (أسفل البطاقة الليمونية).
class MiniStat {
  const MiniStat(this.label, this.value);
  final String label;
  final String value;
}

/// بطاقة المؤشر الرئيسية: رقم رئيسي + تغيّر + رسم نبض + حتى 3 أرقام صغيرة.
class KpiHero extends StatelessWidget {
  const KpiHero({super.key, required this.label, required this.value, this.unit, this.deltaPct, this.spark = const <double>[], this.stats = const <MiniStat>[]});
  final String label;
  final String value;
  final String? unit;
  final double? deltaPct;
  final List<double> spark;
  final List<MiniStat> stats;

  @override
  Widget build(BuildContext context) {
    final dark = C.onBrand;
    return SheenBox(
      radius: 28,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          gradient: C.brand,
          borderRadius: BorderRadius.circular(28),
          boxShadow: <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.18), blurRadius: 34, spreadRadius: -10)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(12.5, c: dark.withValues(alpha: 0.7), w: FontWeight.w600))),
                if (deltaPct != null) DeltaChip(pct: deltaPct!, onBrand: true),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(child: DBig(value, unit: unit, color: dark, size: 38)),
                if (spark.length > 1) SizedBox(width: 110, child: Sparkline(values: spark, color: dark.withValues(alpha: 0.85), height: 44)),
              ],
            ),
            if (stats.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Container(height: 1, color: dark.withValues(alpha: 0.14)),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  for (final s in stats.take(3))
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: dark.withValues(alpha: 0.62), w: FontWeight.w500)),
                          const SizedBox(height: 2),
                          FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(s.value, style: tx(16, c: dark, w: FontWeight.w700))),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// بطاقة إحصاء صغيرة: تسمية + رقم كبير + تغيّر + رسم نبض اختياري.
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.unit, this.deltaPct, this.invertDelta = false, this.icon, this.spark = const <double>[], this.accent, this.onTap});
  final String label;
  final String value;
  final String? unit;
  final double? deltaPct;
  final bool invertDelta;
  final IconData? icon;
  final List<double> spark;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final a = accent ?? C.lime;
    return DCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null)
                Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  decoration: BoxDecoration(color: a.withValues(alpha: 0.14), shape: BoxShape.circle),
                  child: Icon(icon, size: 15, color: a),
                ),
              Expanded(child: DLabel(label)),
            ],
          ),
          const SizedBox(height: 10),
          DBig(value, unit: unit, size: 24),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              if (deltaPct != null) DeltaChip(pct: deltaPct!, invert: invertDelta),
              const Spacer(),
              if (spark.length > 1) SizedBox(width: 64, child: Sparkline(values: spark, color: a, height: 26)),
            ],
          ),
        ],
      ),
    );
  }
}

/// دائرة بحروف أول الاسم (لون ثابت لكل اسم).
class Avatar2 extends StatelessWidget {
  const Avatar2(this.name, {super.key, this.size = 40, this.color});
  final String name;
  final double size;
  final Color? color;

  static const List<Color> _pal = <Color>[C.lime, C.purple, C.orange, C.pink, C.info, C.ok];

  String _initials() {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '•';
    String one(String w) => String.fromCharCode(w.runes.first);
    if (parts.length == 1) return one(parts[0]);
    return one(parts[0]) + one(parts[1]);
  }

  @override
  Widget build(BuildContext context) {
    var h = 7;
    for (final r in name.runes) {
      h = (h * 31 + r) & 0x7fffffff;
    }
    final c = color ?? _pal[h % _pal.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), shape: BoxShape.circle, border: Border.all(color: c.withValues(alpha: 0.35))),
      child: Text(_initials(), style: tx(size * 0.36, c: c, w: FontWeight.w700)),
    );
  }
}

/// كبسولة «مباشر» بنقطة نابضة.
class LivePill extends StatefulWidget {
  const LivePill(this.text, {super.key});
  final String text;
  @override
  State<LivePill> createState() => _LivePillState();
}

class _LivePillState extends State<LivePill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(color: C.lime.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20), border: Border.all(color: C.lime.withValues(alpha: 0.30))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: C.lime, shape: BoxShape.circle, boxShadow: <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.2 + 0.5 * _c.value), blurRadius: 4 + 6 * _c.value, spreadRadius: 1 + 2 * _c.value)]),
            ),
          ),
          const SizedBox(width: 8),
          Text(widget.text, style: tx(11.5, c: C.lime, w: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// شريط مقسّم متراكب (حالات الطلبات مثلًا) بأطراف مستديرة وفراغ بين القطع.
class SegBar extends StatelessWidget {
  const SegBar({super.key, required this.segs, this.height = 10});
  final List<Seg> segs;
  final double height;

  @override
  Widget build(BuildContext context) {
    final live = segs.where((s) => s.value > 0 && !s.value.isNaN && !s.value.isInfinite).toList();
    if (live.isEmpty) {
      return Container(height: height, decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(height)));
    }
    return Row(
      children: <Widget>[
        for (var i = 0; i < live.length; i++)
          Expanded(
            flex: (live[i].value * 1000).round().clamp(1, 100000000).toInt(),
            child: Container(
              height: height,
              margin: EdgeInsetsDirectional.only(end: i == live.length - 1 ? 0 : 2),
              decoration: BoxDecoration(color: live[i].color, borderRadius: BorderRadius.circular(height)),
            ),
          ),
      ],
    );
  }
}

/// مفتاح ألوان: نقطة + اسم + قيمة لكل شريحة.
class SegLegend extends StatelessWidget {
  const SegLegend(this.segs, {super.key});
  final List<Seg> segs;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: <Widget>[
        for (final s in segs)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(s.label, style: tx(11.5, c: C.dim)),
              const SizedBox(width: 6),
              Text(fmtCompact(s.value), style: tx(11.5, w: FontWeight.w700)),
            ],
          ),
      ],
    );
  }
}

/// عنصر رقاقة تصفية (مفتاح، نص، عدّاد اختياري).
class FChip {
  const FChip(this.key, this.label, {this.count});
  final String key;
  final String label;
  final int? count;
}

/// صف رقائق تصفية قابل للتمرير؛ المحددة ليمونية.
class FilterChips2 extends StatelessWidget {
  const FilterChips2({super.key, required this.items, required this.selected, required this.onChanged});
  final List<FChip> items;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final it in items)
            Pressable(
              scale: 0.95,
              onTap: () => onChanged(it.key),
              child: Container(
                margin: const EdgeInsetsDirectional.only(end: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: it.key == selected ? C.lime : C.surface2,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: it.key == selected ? C.lime : C.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(it.label, style: tx(12.5, c: it.key == selected ? C.onBrand : C.text, w: FontWeight.w600)),
                    if (it.count != null) ...<Widget>[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: it.key == selected ? C.onBrand.withValues(alpha: 0.14) : C.surface3, borderRadius: BorderRadius.circular(10)),
                        child: Text('${it.count}', style: tx(10.5, c: it.key == selected ? C.onBrand : C.dim, w: FontWeight.w700)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// عنوان قسم مع وصف صغير وعنصر في الطرف الآخر.
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.sub, this.trailing});
  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: tx(16, w: FontWeight.w700)),
              if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: tx(11.5, c: C.dim))),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// شريط تقدّم رفيع متحرّك (0..1).
class ProgressBar2 extends StatelessWidget {
  const ProgressBar2({super.key, required this.value, this.color, this.height = 6});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: C.surface3,
        alignment: AlignmentDirectional.centerStart,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: clamp01(value)),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => FractionallySizedBox(
            widthFactor: v,
            child: Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(height))),
          ),
        ),
      ),
    );
  }
}
