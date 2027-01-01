import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';

// ─────────────────────────────────────────────────────────────────────────
// أجواء «مركز القيادة» الجديدة: خلفية شفق متحركة، لمعة تنساب على البطاقات،
// نص متدرّج، وبلاطات أيقونات مضيئة. كلها رسوم CustomPainter خفيفة بلا حزم.
// ─────────────────────────────────────────────────────────────────────────

/// خلفية شفق: تدرّج قاعدي عميق + ثلاث كتل ضوئية شاحبة تسبح ببطء خلف المحتوى.
/// ضعها أول عنصر داخل Stack خلف الشاشة كاملة.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, this.child, this.intensity = 1.0});
  final Widget? child;
  final double intensity;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 26))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => CustomPaint(painter: _AuroraPainter(t: _c.value, intensity: widget.intensity), child: child),
      child: widget.child,
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({required this.t, required this.intensity});
  final double t;
  final double intensity;

  void _orb(Canvas canvas, Size size, Offset c, double r, Color color, double alpha) {
    final paint = Paint()
      ..shader = ui.Gradient.radial(c, r, <Color>[color.withValues(alpha: alpha * intensity), color.withValues(alpha: 0)])
      ..blendMode = BlendMode.screen;
    canvas.drawCircle(c, r, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // القاعدة: تدرّج عمودي شديد البرودة.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const <Color>[Color(0xFF0A0A10), Color(0xFF07070A), Color(0xFF0B0B11)],
        ),
    );
    if (size.width <= 0 || size.height <= 0) return;
    final w = size.width;
    final h = size.height;
    // كتلة ليمونية علوية يمين تدور ببطء.
    final a = t * 2 * math.pi;
    _orb(canvas, size, Offset(w * (0.82 + 0.06 * math.cos(a)), h * (0.10 + 0.04 * math.sin(a * 0.8))), w * 0.55, C.auroraLime, 0.055);
    // كتلة بنفسجية يسرى وسط.
    _orb(canvas, size, Offset(w * (0.06 + 0.05 * math.sin(a * 0.6)), h * (0.42 + 0.05 * math.cos(a * 0.7))), w * 0.62, C.auroraViolet, 0.05);
    // كتلة مائية أسفل المنتصف.
    _orb(canvas, size, Offset(w * (0.5 + 0.08 * math.cos(a * 0.5 + 2)), h * (0.9 + 0.03 * math.sin(a))), w * 0.5, C.auroraTeal, 0.035);
    // شبكة نقاط خافتة جدًا تعطي إحساس «غرفة عمليات».
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.018 * intensity);
    const step = 34.0;
    for (var x = step / 2; x < w; x += step) {
      for (var y = step / 2; y < h; y += step) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.t != t || old.intensity != intensity;
}

/// لمعة قطرية تنساب فوق البطاقة مرة كل `period` (تشبه لمعان الزجاج الحقيقي).
/// غلّف به البطاقة مع نفس نصف القطر.
class SheenBox extends StatefulWidget {
  const SheenBox({super.key, required this.child, this.radius = C.rL, this.period = const Duration(seconds: 7), this.strength = 0.10});
  final Widget child;
  final double radius;
  final Duration period;
  final double strength;

  @override
  State<SheenBox> createState() => _SheenBoxState();
}

class _SheenBoxState extends State<SheenBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.period)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        children: <Widget>[
          widget.child,
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(painter: _SheenPainter(t: _c.value, strength: widget.strength), child: const SizedBox.expand()),
          ),
        ],
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  _SheenPainter({required this.t, required this.strength});
  final double t;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    // اللمعة تعبر الشاشة مرة واحدة ثم ترتاح: دورة 0..1 مع فترة سكون.
    final p = Curves.easeInOut.transform(((t * 1.4) - 0.2).clamp(0.0, 1.0).toDouble());
    final cx = size.width * (p * 1.6 - 0.3);
    final w = size.width * 0.35;
    final rect = Rect.fromLTWH(cx - w / 2, -size.height * 0.2, w, size.height * 1.4);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        <Color>[Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: strength), Colors.white.withValues(alpha: 0)],
      )
      ..blendMode = BlendMode.screen;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.5);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SheenPainter old) => old.t != t || old.strength != strength;
}

/// نص متدرّج بالألوان (عناوين كبيرة وأرقام البطل).
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, this.gradient = C.brandText, this.maxLines, this.textAlign});
  final String text;
  final TextStyle style;
  final Gradient gradient;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (rect) => gradient.createShader(Rect.fromLTWH(0, 0, rect.width, rect.height)),
      child: Text(text, maxLines: maxLines, textAlign: textAlign, style: style.copyWith(color: Colors.white)),
    );
  }
}

/// بلاطة أيقونة مضيئة: قرص داكن بحافة ملوّنة وتوهّج خلفي خفيف.
class GlowTile extends StatelessWidget {
  const GlowTile({super.key, required this.icon, required this.color, this.size = 46, this.iconSize, this.filled = false});
  final IconData icon;
  final Color color;
  final double size;
  final double? iconSize;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? C.onBrand : color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: filled ? C.brandSoft : null,
        color: filled ? null : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: color.withValues(alpha: filled ? 0.0 : 0.35)),
        boxShadow: <BoxShadow>[BoxShadow(color: color.withValues(alpha: filled ? 0.35 : 0.18), blurRadius: 16, spreadRadius: -4)],
      ),
      child: Icon(icon, size: iconSize ?? size * 0.48, color: fg),
    );
  }
}

/// لوح زجاجي داكن بتدرّج وحدّ علوي مضيء (للترويسات والبطاقات العائمة).
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = C.rL, this.blur = false, this.borderColor});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: C.glassPanel,
        borderRadius: BorderRadius.circular(radius),
        border: Border(top: BorderSide(color: borderColor ?? C.glassEdge), bottom: BorderSide(color: C.line), left: BorderSide(color: C.line), right: BorderSide(color: C.line)),
        boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: child,
    );
    if (!blur) return box;
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: box));
  }
}

/// حلقة تدور حول زر المركز: تدرّج مخروطي ليموني يدور بلا توقف.
class OrbitRing extends StatefulWidget {
  const OrbitRing({super.key, required this.child, this.size = 66, this.duration = const Duration(seconds: 6)});
  final Widget child;
  final double size;
  final Duration duration;

  @override
  State<OrbitRing> createState() => _OrbitRingState();
}

class _OrbitRingState extends State<OrbitRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          return CustomPaint(
            painter: _OrbitPainter(t: _c.value),
            child: Center(child: child),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      rect,
      t * 2 * math.pi,
      math.pi * 1.35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.sweep(c, const <Color>[Colors.transparent, C.glow, C.lime], null, TileMode.clamp, t * 2 * math.pi, t * 2 * math.pi + math.pi * 1.35),
    );
    // نقطة لامعة على رأس القوس.
    final head = t * 2 * math.pi + math.pi * 1.35;
    final p = c + Offset(math.cos(head), math.sin(head)) * r;
    canvas.drawCircle(p, 2.6, Paint()..color = C.glow);
  }

  @override
  bool shouldRepaint(_OrbitPainter old) => old.t != t;
}
