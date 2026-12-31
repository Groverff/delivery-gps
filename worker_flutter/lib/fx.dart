import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'haptics.dart';
import 'sfx.dart';
import 'theme.dart';

// ─────────────────────────────────────────────────────────────────────────
// مكتبة الحركات الصغيرة (micro-interactions) المشتركة بين تطبيق المالك وتطبيق العامل.
// كلها مكتوبة من الصفر بلا حزم خارجية، وتتلوّن بألوان هوية كل تطبيق (C.violet).
// ─────────────────────────────────────────────────────────────────────────

class Fx {
  static Offset? lastTap;
  static bool _inited = false;

  /// يتتبّع آخر موضع لمس (تحتاجه حركة «الطيران إلى السلة»).
  static void init() {
    if (_inited) return;
    _inited = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_track);
  }

  static void _track(PointerEvent e) {
    if (e is PointerDownEvent) lastTap = e.position;
  }
}

// ───────────────────── 1) انتقال الصفحات + صوت التنقل ─────────────────────

/// انتقال صفحة: تدخل من الأسفل قليلًا مع تلاشٍ وتكبير، والصفحة التي تحتها تتراجع وتعتم.
class FxTransitions extends PageTransitionsBuilder {
  const FxTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final inA = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    final outA = secondaryAnimation.drive(CurveTween(curve: Curves.easeOutCubic));
    return ScaleTransition(
      scale: Tween<double>(begin: 1.0, end: 0.965).animate(outA),
      child: FadeTransition(
        opacity: Tween<double>(begin: 1.0, end: 0.55).animate(outA),
        child: FadeTransition(
          opacity: inA,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0.0, 0.05), end: Offset.zero).animate(inA),
            child: ScaleTransition(scale: Tween<double>(begin: 0.975, end: 1.0).animate(inA), child: child),
          ),
        ),
      ),
    );
  }
}

/// يصدر صوت «وووش» عند فتح صفحة وصوتًا عكسيًا عند الرجوع، و«فقاعة» عند النوافذ السفلية.
class FxNavObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return;
    if (route is PageRoute) {
      Sfx.page();
    } else {
      Sfx.pop();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) Sfx.back();
  }
}

// ───────────────────── 2) عدّ الأرقام ─────────────────────

/// رقم يعدّ من الصفر إلى قيمته (ويتحرك بسلاسة عند تغيّرها).
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.format, this.style, this.duration = const Duration(milliseconds: 1000)});
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(format(v), maxLines: 1, style: style),
    );
  }
}

// ───────────────────── 3) دخول متتابع ─────────────────────

/// يدخل العنصر بتأخير يعتمد على ترتيبه (تلاشٍ + صعود خفيف).
class Stagger extends StatelessWidget {
  const Stagger({super.key, required this.index, required this.child, this.step = 70, this.dy = 22});
  final int index;
  final Widget child;
  final int step;
  final double dy;

  @override
  Widget build(BuildContext context) {
    final delay = math.min(index * step, 560);
    final total = 420 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1.0, curve: Curves.easeOutCubic),
      builder: (context, t, c) => Opacity(opacity: t.clamp(0.0, 1.0).toDouble(), child: Transform.translate(offset: Offset(0, (1 - t) * dy), child: c)),
      child: child,
    );
  }
}

// ───────────────────── 4) نقطة النبض الحيّة ─────────────────────

class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.color, this.size = 10});
  final Color? color;
  final double size;
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.color ?? C.ok;
    final s = widget.size;
    return SizedBox(
      width: s * 2.6,
      height: s * 2.6,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                width: s * (1 + 1.6 * t),
                height: s * (1 + 1.6 * t),
                decoration: BoxDecoration(shape: BoxShape.circle, color: col.withValues(alpha: 0.45 * (1 - t))),
              ),
              Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: col)),
            ],
          );
        },
      ),
    );
  }
}

// ───────────────────── 5) هيكل التحميل اللامع ─────────────────────

class Shimmer extends StatefulWidget {
  const Shimmer({super.key, this.width, this.height = 16, this.radius = 10});
  final double? width;
  final double height;
  final double radius;
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * 3 - 1.5;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(t - 1, 0),
              end: Alignment(t + 1, 0),
              colors: <Color>[C.surface2, C.surface3, C.surface2],
              stops: const <double>[0.2, 0.5, 0.8],
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────── 6) اهتزاز الخطأ ─────────────────────

/// غيّر قيمة trigger (مثلًا ++n) فيهتزّ المحتوى أفقيًا ويصدر صوت الخطأ.
class Shaker extends StatefulWidget {
  const Shaker({super.key, required this.trigger, required this.child, this.sound = true});
  final int trigger;
  final Widget child;
  final bool sound;
  @override
  State<Shaker> createState() => _ShakerState();
}

class _ShakerState extends State<Shaker> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));

  @override
  void didUpdateWidget(Shaker old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) {
      _c.forward(from: 0);
      if (widget.sound) Hx.warn();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, c) {
        final t = _c.value;
        return Transform.translate(offset: Offset(math.sin(t * math.pi * 7) * (1 - t) * 12, 0), child: c);
      },
      child: widget.child,
    );
  }
}

// ───────────────────── 7) مفتاح نابض ─────────────────────

/// مفتاح تشغيل/إيقاف: ينزلق بنبضة ويصدر «تكّة» مختلفة للتشغيل والإيقاف.
class FxSwitch extends StatelessWidget {
  const FxSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              Sfx.toggle(!value);
              onChanged!(!value);
            }
          : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          width: 52,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? C.violet : C.surface3,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: value ? Colors.transparent : C.line),
            boxShadow: value ? <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.4), blurRadius: 12)] : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              width: value ? 24 : 20,
              height: value ? 24 : 20,
              decoration: BoxDecoration(shape: BoxShape.circle, color: value ? C.onBrand : C.dim),
            ),
          ),
        ),
      ),
    );
  }
}

/// بديل SwitchListTile: عنوان + وصف + مفتاح نابض (contentPadding وactiveThumbColor للتوافق فقط).
class FxSwitchTile extends StatelessWidget {
  const FxSwitchTile({super.key, required this.value, required this.onChanged, required this.title, this.subtitle, this.contentPadding, this.activeThumbColor});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  final Color? activeThumbColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChanged == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      Sfx.toggle(!value);
                      onChanged!(!value);
                    },
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[title, if (subtitle != null) ...<Widget>[const SizedBox(height: 2), subtitle!]]),
            ),
          ),
          const SizedBox(width: 12),
          FxSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

// ───────────────────── 8) اسحب للتأكيد ─────────────────────

class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({super.key, required this.label, required this.onConfirmed, this.height = 58, this.color});
  final String label;
  final VoidCallback onConfirmed;
  final double height;
  final Color? color;
  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> {
  double _p = 0;
  bool _drag = false;
  bool _done = false;
  int _tick = 0;

  void _release() {
    if (_done) return;
    if (_p > 0.88) {
      setState(() {
        _p = 1;
        _drag = false;
        _done = true;
      });
      Hx.heartbeat();
      widget.onConfirmed();
    } else {
      setState(() {
        _p = 0;
        _drag = false;
        _tick = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final col = widget.color ?? C.violet;
    final h = widget.height;
    final knob = h - 10;
    return LayoutBuilder(
      builder: (context, cs) {
        final w = cs.maxWidth.isFinite ? cs.maxWidth : 300.0;
        final travel = math.max(1.0, w - knob - 10);
        final dur = _drag ? Duration.zero : const Duration(milliseconds: 240);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _done ? null : (_) => setState(() => _drag = true),
          onHorizontalDragUpdate: _done
              ? null
              : (d) {
                  final delta = (d.primaryDelta ?? 0) / travel * (rtl ? -1 : 1);
                  final np = (_p + delta).clamp(0.0, 1.0).toDouble();
                  final k = (np * 8).floor();
                  if (k != _tick) {
                    _tick = k;
                    HapticFeedback.selectionClick();
                    Sfx.tick();
                  }
                  setState(() => _p = np);
                },
          onHorizontalDragEnd: (_) => _release(),
          onHorizontalDragCancel: _release,
          child: Container(
            height: h,
            width: double.infinity,
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(h / 2), border: Border.all(color: col.withValues(alpha: 0.45))),
            child: Stack(
              children: <Widget>[
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: dur,
                    width: knob + 10 + _p * travel,
                    decoration: BoxDecoration(color: col.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(h / 2)),
                  ),
                ),
                Center(child: Opacity(opacity: (1 - _p * 1.4).clamp(0.0, 1.0).toDouble(), child: Text(widget.label, style: tx(14.5, c: C.dim, w: FontWeight.w600)))),
                AnimatedPositionedDirectional(
                  duration: dur,
                  curve: Curves.easeOut,
                  start: 5 + _p * travel,
                  top: 5,
                  child: Container(
                    width: knob,
                    height: knob,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: C.brand, boxShadow: <BoxShadow>[BoxShadow(color: col.withValues(alpha: 0.5), blurRadius: 14)]),
                    child: Icon(_done ? Icons.check_rounded : (rtl ? Icons.keyboard_double_arrow_left_rounded : Icons.keyboard_double_arrow_right_rounded), color: C.onBrand, size: 26),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────── 9) شارة تقفز عند تغيّر العدد ─────────────────────

class PopBadge extends StatefulWidget {
  const PopBadge({super.key, required this.count, this.color, this.textColor});
  final int count;
  final Color? color;
  final Color? textColor;
  @override
  State<PopBadge> createState() => _PopBadgeState();
}

class _PopBadgeState extends State<PopBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void didUpdateWidget(PopBadge old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count && widget.count > 0) {
      _c.forward(from: 0);
      if (widget.count > old.count) Sfx.pop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count <= 0) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _c,
      builder: (context, c) {
        final s = _c.isAnimating ? 0.45 + 0.55 * Curves.elasticOut.transform(_c.value) : 1.0;
        return Transform.scale(scale: s, child: c);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
        constraints: const BoxConstraints(minWidth: 18),
        decoration: BoxDecoration(color: widget.color ?? C.violet, borderRadius: BorderRadius.circular(10)),
        child: Text(widget.count > 99 ? '99+' : '${widget.count}', textAlign: TextAlign.center, style: tx(10.5, c: widget.textColor ?? C.onBrand, w: FontWeight.w800)),
      ),
    );
  }
}

// ───────────────────── 10) رقم يتبدّل بانزلاق ─────────────────────

class RollText extends StatelessWidget {
  const RollText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).animate(a), child: child),
      ),
      child: Text(text, key: ValueKey<String>(text), style: style),
    );
  }
}

// ───────────────────── 11) بطاقة تميل مع اللمس ─────────────────────

/// تميل البطاقة ثلاثية الأبعاد نحو إصبعك وترتدّ عند الإفلات (لا تعترض التمرير).
class TiltCard extends StatefulWidget {
  const TiltCard({super.key, required this.child, this.maxTilt = 0.12});
  final Widget child;
  final double maxTilt;
  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> {
  Offset _t = Offset.zero;
  bool _active = false;

  void _move(PointerEvent e) {
    final box = context.size;
    if (box == null || box.width <= 0 || box.height <= 0) return;
    final nx = ((e.localPosition.dx / box.width) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    final ny = ((e.localPosition.dy / box.height) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    setState(() {
      _t = Offset(nx, ny);
      _active = true;
    });
  }

  void _end(PointerEvent e) {
    setState(() {
      _t = Offset.zero;
      _active = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(-_t.dy * widget.maxTilt)
      ..rotateY(_t.dx * widget.maxTilt);
    return Listener(
      onPointerDown: _move,
      onPointerMove: _move,
      onPointerUp: _end,
      onPointerCancel: _end,
      child: AnimatedContainer(
        duration: Duration(milliseconds: _active ? 90 : 600),
        curve: _active ? Curves.easeOut : Curves.elasticOut,
        transform: m,
        transformAlignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

// ───────────────────── 12) سحب الصف لإظهار أزرار ─────────────────────

class SwipeAction {
  const SwipeAction(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
}

/// اسحب الصف نحو بدايته فتظهر خلفه أزرار سريعة (اتصال، واتساب…).
class SwipeReveal extends StatefulWidget {
  const SwipeReveal({super.key, required this.child, required this.actions, this.radius = 18});
  final Widget child;
  final List<SwipeAction> actions;
  final double radius;
  @override
  State<SwipeReveal> createState() => _SwipeRevealState();
}

class _SwipeRevealState extends State<SwipeReveal> {
  double _open = 0;
  bool _drag = false;
  bool _half = false;

  double get _max => widget.actions.length * 74.0;

  void _settle() {
    final go = _open > _max * 0.45 ? _max : 0.0;
    setState(() {
      _open = go;
      _drag = false;
      _half = go > 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final sign = rtl ? 1.0 : -1.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SizedBox(
                width: _max,
                child: Row(
                  children: <Widget>[
                    for (final a in widget.actions)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            Sfx.tap();
                            setState(() => _open = 0);
                            a.onTap();
                          },
                          child: Container(
                            color: a.color.withValues(alpha: 0.2),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[Icon(a.icon, color: a.color, size: 22), const SizedBox(height: 3), Text(a.label, style: tx(10.5, c: a.color, w: FontWeight.w600))]),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          GestureDetector(
            onHorizontalDragStart: (_) => setState(() => _drag = true),
            onHorizontalDragUpdate: (d) {
              final nv = (_open + (d.primaryDelta ?? 0) * (rtl ? 1.0 : -1.0)).clamp(0.0, _max).toDouble();
              final half = nv > _max * 0.45;
              if (half != _half) {
                _half = half;
                HapticFeedback.selectionClick();
              }
              setState(() => _open = nv);
            },
            onHorizontalDragEnd: (_) => _settle(),
            onHorizontalDragCancel: _settle,
            child: AnimatedContainer(
              duration: _drag ? Duration.zero : const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              transform: Matrix4.translationValues(sign * _open, 0, 0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── 13) اسحب للتحديث مع مركبة تعبر الطريق ─────────────────────

class VehicleRefresh extends StatefulWidget {
  const VehicleRefresh({super.key, required this.child, required this.onRefresh, this.car = false});
  final Widget child;
  final Future<void> Function() onRefresh;
  final bool car;
  @override
  State<VehicleRefresh> createState() => _VehicleRefreshState();
}

class _VehicleRefreshState extends State<VehicleRefresh> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    Sfx.sync();
    final t = Future<void>.delayed(const Duration(milliseconds: 900));
    try {
      await widget.onRefresh();
    } catch (_) {}
    await t;
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        RefreshIndicator(color: C.violet, backgroundColor: C.surface2, onRefresh: _run, child: widget.child),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: _busy ? _RoadStrip(key: const ValueKey<int>(1), car: widget.car) : const SizedBox.shrink(key: ValueKey<int>(0)),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoadStrip extends StatefulWidget {
  const _RoadStrip({super.key, required this.car});
  final bool car;
  @override
  State<_RoadStrip> createState() => _RoadStripState();
}

class _RoadStripState extends State<_RoadStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      height: 46,
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      decoration: BoxDecoration(color: C.surface2.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return CustomPaint(
            painter: _RoadPainter(t: _c.value, color: C.violet),
            child: LayoutBuilder(
              builder: (context, cs) {
                final x = cs.maxWidth * _c.value;
                final pos = rtl ? cs.maxWidth - x - 28 : x - 28;
                return Stack(
                  children: <Widget>[
                    Positioned(left: pos, top: 6, child: Transform.flip(flipX: rtl, child: Icon(widget.car ? Icons.directions_car_filled_rounded : Icons.two_wheeler_rounded, color: C.violet, size: 28))),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.t, required this.color});
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 9;
    final p = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 14.0;
    const gap = 12.0;
    var x = -((t * (dash + gap)) % (dash + gap));
    while (x < size.width) {
      canvas.drawLine(Offset(math.max(0, x), y), Offset(math.min(size.width, x + dash), y), p);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.t != t;
}

// ───────────────────── 14) نجاح: علامة تُرسم + قصاصات ملوّنة ─────────────────────

void showSuccessBurst(BuildContext context, {String? label, bool sound = true}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Burst(label: label, onDone: () => entry.remove()));
  overlay.insert(entry);
  if (sound) Sfx.success();
}

class _Burst extends StatefulWidget {
  const _Burst({required this.label, required this.onDone});
  final String? label;
  final VoidCallback onDone;
  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final List<List<double>> _seeds;

  @override
  void initState() {
    super.initState();
    final r = math.Random(7);
    _seeds = <List<double>>[for (var i = 0; i < 46; i++) <double>[r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()]];
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(painter: _BurstPainter(t: t, seeds: _seeds)),
              if (widget.label != null)
                Align(
                  alignment: const Alignment(0, 0.18),
                  child: Opacity(
                    opacity: (t < 0.2 ? t / 0.2 : (t > 0.8 ? (1 - t) / 0.2 : 1.0)).clamp(0.0, 1.0).toDouble(),
                    child: Material(type: MaterialType.transparency, child: Text(widget.label!, style: tx(20, w: FontWeight.w800))),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.t, required this.seeds});
  final double t;
  final List<List<double>> seeds;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = t < 0.75 ? 1.0 : (1 - t) / 0.25;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: 0.32 * dim));
    final c = Offset(size.width / 2, size.height * 0.4);
    final pop = Curves.elasticOut.transform((t / 0.32).clamp(0.0, 1.0).toDouble());
    final fade = t < 0.8 ? 1.0 : (1 - t) / 0.2;
    // حلقة تتوسّع
    final rt = Curves.easeOut.transform((t / 0.6).clamp(0.0, 1.0).toDouble());
    canvas.drawCircle(c, 50 + 70 * rt, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4 * (1 - rt) + 0.5
      ..color = C.violet.withValues(alpha: 0.7 * (1 - rt)));
    // قرص
    canvas.drawCircle(c, 48 * pop, Paint()..color = C.violet.withValues(alpha: fade.clamp(0.0, 1.0).toDouble()));
    // علامة الصح تُرسم تدريجيًا
    final ck = ((t - 0.1) / 0.28).clamp(0.0, 1.0).toDouble();
    if (ck > 0) {
      final path = Path()
        ..moveTo(c.dx - 18, c.dy + 2)
        ..lineTo(c.dx - 5, c.dy + 15)
        ..lineTo(c.dx + 20, c.dy - 13);
      final m = path.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * Curves.easeInOut.transform(ck)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = C.onBrand.withValues(alpha: fade.clamp(0.0, 1.0).toDouble()),
      );
    }
    // قصاصات
    final cols = <Color>[C.violet, C.glow, C.ok, C.warn, C.pink, Colors.white];
    final tt = t * 1.9;
    for (var i = 0; i < seeds.length; i++) {
      final s = seeds[i];
      final ang = -math.pi / 2 + (s[0] - 0.5) * 2.4;
      final sp = 240 + s[1] * 440;
      final x = c.dx + math.cos(ang) * sp * tt * 0.6;
      final y = c.dy + math.sin(ang) * sp * tt * 0.6 + 0.5 * 880 * tt * tt * 0.5;
      final a = (1 - ((t - 0.5) / 0.5).clamp(0.0, 1.0)).clamp(0.0, 1.0).toDouble();
      if (a <= 0) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(s[2] * 6 + tt * (3 + s[3] * 8));
      final w = 5 + s[3] * 5;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.55), const Radius.circular(1.5)), Paint()..color = cols[i % cols.length].withValues(alpha: a));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

// ───────────────────── 15) عدّاد دوران المحرك عند بدء الدوام ─────────────────────

void showRevGauge(BuildContext context, {required String label, bool car = false}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Rev(label: label, onDone: () => entry.remove()));
  overlay.insert(entry);
  if (car) {
    Sfx.car();
  } else {
    Sfx.moto();
  }
  HapticFeedback.mediumImpact();
}

class _Rev extends StatefulWidget {
  const _Rev({required this.label, required this.onDone});
  final String label;
  final VoidCallback onDone;
  @override
  State<_Rev> createState() => _RevState();
}

class _RevState extends State<_Rev> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final op = (t < 0.1 ? t / 0.1 : (t > 0.86 ? (1 - t) / 0.14 : 1.0)).clamp(0.0, 1.0).toDouble();
          // الإبرة: ترتفع بسرعة إلى الحد الأقصى ثم تهبط إلى الخمول
          double v;
          if (t < 0.45) {
            v = Curves.easeInCubic.transform(t / 0.45);
          } else if (t < 0.55) {
            v = 1.0 - (t - 0.45) / 0.1 * 0.06;
          } else if (t < 0.85) {
            v = 0.94 - 0.72 * Curves.easeOut.transform((t - 0.55) / 0.3);
          } else {
            v = 0.22;
          }
          return Opacity(
            opacity: op,
            child: Container(
              color: Colors.black.withValues(alpha: 0.55),
              alignment: Alignment.center,
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(width: 250, height: 250, child: CustomPaint(painter: _TachPainter(v: v))),
                    const SizedBox(height: 6),
                    Text(widget.label, style: tx(22, w: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TachPainter extends CustomPainter {
  _TachPainter({required this.v});
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    const start = math.pi * 5 / 6;
    const sweep = math.pi * 4 / 3;
    canvas.drawCircle(c, r + 4, Paint()..color = C.surface);
    canvas.drawCircle(c, r + 4, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = C.violet.withValues(alpha: 0.5));
    // قوس الإنجاز
    canvas.drawArc(Rect.fromCircle(center: c, radius: r - 12), start, sweep, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = C.surface3);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r - 12), start, sweep * v, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = v > 0.8 ? C.bad : C.violet);
    // العلامات والأرقام
    for (var i = 0; i <= 8; i++) {
      final a = start + sweep * i / 8;
      final p1 = c + Offset(math.cos(a), math.sin(a)) * (r - 28);
      final p2 = c + Offset(math.cos(a), math.sin(a)) * (r - 40);
      canvas.drawLine(p1, p2, Paint()
        ..strokeWidth = 2.5
        ..color = i >= 7 ? C.bad : C.dim);
      final tp = TextPainter(text: TextSpan(text: '$i', style: tx(13, c: i >= 7 ? C.bad : C.dim, w: FontWeight.w600)), textDirection: TextDirection.ltr)..layout();
      final pt = c + Offset(math.cos(a), math.sin(a)) * (r - 58);
      tp.paint(canvas, pt - Offset(tp.width / 2, tp.height / 2));
    }
    // الإبرة
    final na = start + sweep * v;
    final tip = c + Offset(math.cos(na), math.sin(na)) * (r - 30);
    canvas.drawLine(c, tip, Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = C.bad);
    canvas.drawCircle(c, 9, Paint()..color = C.text);
    canvas.drawCircle(c, 4, Paint()..color = C.bg);
  }

  @override
  bool shouldRepaint(_TachPainter old) => old.v != v;
}

// ───────────────────── 16) نقطة تطير إلى السلة ─────────────────────

/// تطلق نقطة من موضع آخر لمسة إلى [to] (افتراضيًا أسفل الشاشة حيث المجموع).
void flyDot(BuildContext context, {Offset? to, Color? color}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final size = MediaQuery.of(context).size;
  final from = Fx.lastTap ?? Offset(size.width / 2, size.height * 0.5);
  final dest = to ?? Offset(size.width / 2, size.height - 70);
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Fly(from: from, to: dest, color: color ?? C.violet, onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _Fly extends StatefulWidget {
  const _Fly({required this.from, required this.to, required this.color, required this.onDone});
  final Offset from;
  final Offset to;
  final Color color;
  final VoidCallback onDone;
  @override
  State<_Fly> createState() => _FlyState();
}

class _FlyState extends State<_Fly> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_c.value);
          final a = widget.from;
          final b = widget.to;
          final ctl = Offset((a.dx + b.dx) / 2, math.min(a.dy, b.dy) - 110);
          final x = (1 - t) * (1 - t) * a.dx + 2 * (1 - t) * t * ctl.dx + t * t * b.dx;
          final y = (1 - t) * (1 - t) * a.dy + 2 * (1 - t) * t * ctl.dy + t * t * b.dy;
          final s = 1.0 - 0.55 * t;
          return Stack(
            children: <Widget>[
              Positioned(
                left: x - 10,
                top: y - 10,
                child: Transform.scale(
                  scale: s,
                  child: Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color, boxShadow: <BoxShadow>[BoxShadow(color: widget.color.withValues(alpha: 0.6), blurRadius: 12)])),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ───────────────────── 17) رسوم صغيرة للبطاقات ─────────────────────

/// خط بياني صغير يُرسم تدريجيًا مع تعبئة متدرجة.
class FxSpark extends StatelessWidget {
  const FxSpark({super.key, required this.values, this.color, this.height = 44});
  final List<double> values;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final col = color ?? C.violet;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(size: Size.infinite, painter: _FxSparkPainter(values, col, t)),
      ),
    );
  }
}

class _FxSparkPainter extends CustomPainter {
  _FxSparkPainter(this.v, this.color, this.t);
  final List<double> v;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2 || size.width <= 0 || size.height <= 0) return;
    var lo = v.reduce(math.min);
    var hi = v.reduce(math.max);
    if (hi - lo < 1e-9) {
      hi = lo + 1;
      lo = lo - 1;
    }
    const pad = 4.0;
    final pts = <Offset>[
      for (var i = 0; i < v.length; i++) Offset(size.width * i / (v.length - 1), pad + (size.height - pad * 2) * (1 - (v[i] - lo) / (hi - lo))),
    ];
    final line = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      final mx = (p0.dx + p1.dx) / 2;
      line.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    final m = line.computeMetrics().first;
    final part = m.extractPath(0, m.length * t);
    final fill = Path.from(part);
    final end = m.getTangentForOffset(m.length * t)?.position ?? pts.last;
    fill
      ..lineTo(end.dx, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[color.withValues(alpha: 0.30), color.withValues(alpha: 0.0)]).createShader(Offset.zero & size));
    canvas.drawPath(part, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = color);
    canvas.drawCircle(end, 3.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FxSparkPainter old) => old.t != t || old.v != v || old.color != color;
}

/// حلقة تقدّم تدور من الصفر إلى قيمتها (0..1) ويتوسطها [child].
class FxRing extends StatelessWidget {
  const FxRing({super.key, required this.value, this.size = 92, this.color, this.child, this.stroke});
  final double value;
  final double size;
  final Color? color;
  final Widget? child;
  final double? stroke;

  @override
  Widget build(BuildContext context) {
    final col = color ?? C.violet;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0).toDouble();
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: v),
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(painter: _FxRingPainter(t, col, stroke ?? size * 0.12), child: Center(child: child)),
      ),
    );
  }
}

class _FxRingPainter extends CustomPainter {
  _FxRingPainter(this.t, this.color, this.stroke);
  final double t;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = C.line);
    if (t <= 0) return;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * t, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(_FxRingPainter old) => old.t != t || old.color != color;
}

/// أعمدة تنمو من الأسفل بالتتابع؛ [highlight] = العمود المميَّز (آخر يوم مثلًا).
class FxBars extends StatelessWidget {
  const FxBars({super.key, required this.values, this.labels = const <String>[], this.highlight, this.height = 84, this.color});
  final List<double> values;
  final List<String> labels;
  final int? highlight;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final col = color ?? C.violet;
    var hi = 0.0;
    for (final x in values) {
      if (x > hi) hi = x;
    }
    if (hi <= 0) hi = 1;
    return SizedBox(
      height: height + (labels.isEmpty ? 0 : 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: height,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0.0, end: (values[i] / hi).clamp(0.03, 1.0).toDouble()),
                        duration: Duration(milliseconds: 600 + i * 90),
                        curve: Curves.easeOutCubic,
                        builder: (context, f, _) => Container(
                          width: 14,
                          height: math.max(3.0, height * f),
                          decoration: BoxDecoration(
                            color: i == highlight ? col : col.withValues(alpha: 0.32),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(7), bottom: Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (labels.length > i) ...<Widget>[const SizedBox(height: 5), Text(labels[i], maxLines: 1, style: tx(9.5, c: i == highlight ? C.text : C.dim))],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────────────── 18) إعداد الصوت ─────────────────────

/// بطاقة «الأصوات»: مفتاح تشغيل ومقياس مستوى الصوت. تُوضع في شاشة الإعدادات.
class SoundSettingsCard extends StatefulWidget {
  const SoundSettingsCard({super.key});
  @override
  State<SoundSettingsCard> createState() => _SoundSettingsCardState();
}

class _SoundSettingsCardState extends State<SoundSettingsCard> {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Sfx.on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Sfx.on ? C.violet : C.dim, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('الأصوات والمؤثرات', style: tx(14.5, w: FontWeight.w700)),
                    Text('نقر، تنقل، نجاح، محرك دراجة وسيارة، منبّه', style: tx(11.5, c: C.dim)),
                  ],
                ),
              ),
              FxSwitch(
                value: Sfx.on,
                onChanged: (v) {
                  setState(() => Sfx.on = v);
                  Sfx.save();
                },
              ),
            ],
          ),
          if (Sfx.on)
            SliderTheme(
              data: SliderTheme.of(context).copyWith(activeTrackColor: C.violet, inactiveTrackColor: C.surface3, thumbColor: C.violet, overlayColor: C.violet.withValues(alpha: 0.12), trackHeight: 4),
              child: Slider(
                value: Sfx.vol,
                onChanged: (v) => setState(() => Sfx.vol = v),
                onChangeEnd: (v) {
                  Sfx.save();
                  Sfx.success();
                },
              ),
            ),
        ],
      ),
    );
  }
}
