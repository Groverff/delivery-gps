import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'state.dart';
import 'theme.dart';

/// شكل نبضة (QRS) بسيط: قمة حادة + هبوط + موجة T. x بوحدة «دقائق».
double _beat(double x) {
  final r = math.exp(-(x * x) / 0.35);
  final s = -0.35 * math.exp(-((x - 0.9) * (x - 0.9)) / 0.4);
  final t = 0.22 * math.exp(-((x - 2.3) * (x - 2.3)) / 1.3);
  return r + s + t;
}

class PulsePainter extends CustomPainter {
  PulsePainter({required this.t, required this.events, required this.now, required this.activity, required this.kick});

  final double t; // 0..1 دورة المسح
  final List<DateTime> events;
  final DateTime now;
  final double activity; // 0..1 مدى نشاط الساعة الأخيرة
  final double kick; // 0..1 تقدّم نبضة التسليم الجديدة (0 = لا شيء)

  double _yAt(double f, double h, double mid, double amp) {
    var y = mid + math.sin(f * 16 + t * 2 * math.pi) * h * (0.018 + 0.03 * activity);
    for (final e in events) {
      final mins = now.difference(e).inMilliseconds / 60000.0;
      final fe = 1 - mins / 60.0;
      if (fe < -0.05 || fe > 1.05) continue;
      y -= _beat((f - fe) * 60) * amp;
    }
    if (kick > 0 && kick < 1) {
      y -= _beat((f - 0.965) * 60) * amp * (1 - kick) * 1.15;
    }
    return y;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final mid = h * 0.62;
    final amp = h * (0.34 + 0.2 * activity);
    final path = Path();
    const n = 200;
    for (var i = 0; i <= n; i++) {
      final f = i / n;
      final x = w * f;
      final y = _yAt(f, h, mid, amp);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final shader = ui.Gradient.linear(
      Offset.zero,
      Offset(w, 0),
      <Color>[C.violet.withValues(alpha: 0.04), C.violetL.withValues(alpha: 0.55), C.glow.withValues(alpha: 0.85)],
      <double>[0.0, 0.7, 1.0],
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..shader = shader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );
    // رأس المسح المتوهّج
    final hf = t % 1.0;
    final hx = w * hf;
    final hy = _yAt(hf, h, mid, amp);
    canvas.drawCircle(Offset(hx, hy), 7, Paint()..color = C.glow.withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawCircle(Offset(hx, hy), 2.4, Paint()..color = Colors.white);
    // حلقة النبضة الجديدة
    if (kick > 0 && kick < 1) {
      final cx = w * 0.965;
      final cy = _yAt(0.965, h, mid, amp);
      canvas.drawCircle(
        Offset(cx, cy),
        6 + 38 * kick,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = C.glow.withValues(alpha: 0.7 * (1 - kick)),
      );
    }
    // خط الأساس الخافت
    canvas.drawLine(Offset(0, h - 0.5), Offset(w, h - 0.5), Paint()..color = C.line);
  }

  @override
  bool shouldRepaint(covariant PulsePainter old) => true;
}

/// شريط النبض الحي — يظهر أعلى كل شاشة. كل تسليم خلال آخر ساعة = نبضة.
class PulseStrip extends StatefulWidget {
  const PulseStrip({super.key, required this.st, this.height = 54});
  final AppState st;
  final double height;

  @override
  State<PulseStrip> createState() => _PulseStripState();
}

class _PulseStripState extends State<PulseStrip> with TickerProviderStateMixin {
  late final AnimationController _loop;
  late final AnimationController _kick;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();
    _kick = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    widget.st.pulseKick.addListener(_onKick);
  }

  void _onKick() {
    if (mounted) _kick.forward(from: 0);
  }

  @override
  void dispose() {
    widget.st.pulseKick.removeListener(_onKick);
    _loop.dispose();
    _kick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_loop, _kick]),
        builder: (context, _) {
          final ev = widget.st.recentEvents();
          final act = math.min(1.0, ev.length / 8.0);
          return SizedBox(
            height: widget.height,
            width: double.infinity,
            child: CustomPaint(
              painter: PulsePainter(
                t: _loop.value,
                events: ev,
                now: DateTime.now(),
                activity: act,
                kick: _kick.isAnimating ? _kick.value : 0,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// شاشة البداية: يُرسم خط نبض بعدد نبضات = عدد توصيلات اليوم.
class SplashPulse extends StatefulWidget {
  const SplashPulse({super.key, required this.count, required this.onDone, this.title = 'نبض التوزيع'});
  final int count;
  final String title;
  final VoidCallback onDone;

  @override
  State<SplashPulse> createState() => _SplashPulseState();
}

class _SplashPulseState extends State<SplashPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));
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
    return Scaffold(
      backgroundColor: C.bg,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final p = Curves.easeInOut.transform(_c.value);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: CustomPaint(painter: _SplashPainter(p, widget.count)),
                ),
                const SizedBox(height: 18),
                Opacity(
                  opacity: math.min(1.0, p * 1.6),
                  child: Text(widget.title, style: tx(26, w: FontWeight.w700)),
                ),
                const SizedBox(height: 6),
                Opacity(
                  opacity: math.min(1.0, math.max(0.0, (p - 0.4) * 2)),
                  child: Text(
                    widget.count == 0 ? 'يوم جديد — لننبض' : '${widget.count} توصيلة اليوم',
                    style: tx(14, c: C.dim),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SplashPainter extends CustomPainter {
  _SplashPainter(this.p, this.count);
  final double p;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h * 0.55;
    final beats = math.max(1, math.min(count, 9));
    final path = Path();
    final upto = (w * p).floor();
    for (var x = 0; x <= upto; x += 2) {
      final f = x / w;
      var y = mid;
      for (var i = 0; i < beats; i++) {
        final c = (i + 1) / (beats + 1);
        y -= _beat((f - c) * 34) * h * 0.42;
      }
      if (x == 0) {
        path.moveTo(x.toDouble(), y);
      } else {
        path.lineTo(x.toDouble(), y);
      }
    }
    final shader = ui.Gradient.linear(Offset.zero, Offset(w, 0), <Color>[C.violet.withValues(alpha: 0.0), C.violetL, C.glow], <double>[0.0, 0.6, 1.0]);
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..shader = shader..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _SplashPainter old) => old.p != p || old.count != count;
}
