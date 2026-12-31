import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'haptics.dart';
import 'pulse.dart';
import 'sfx.dart';
import 'state.dart';
import 'theme.dart';

/// ضغط «نابض» (spring): ينكمش عند اللمس ويرتدّ عند الإفلات.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = 0.94});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: active ? (_) => _set(true) : null,
      onTapUp: active ? (_) => _set(false) : null,
      onTapCancel: active ? () => _set(false) : null,
      onTap: widget.onTap == null
          ? null
          : () {
              Sfx.tap();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              Sfx.pop();
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        duration: Duration(milliseconds: _down ? 90 : 450),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// بطاقة زجاجية. blur=true يضيف تمويه الخلفية (استعمله باعتدال).
class GlassBox extends StatelessWidget {
  const GlassBox({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.radius = 22, this.blur = false, this.tint});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: C.line),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[(tint ?? Colors.white).withValues(alpha: 0.09), (tint ?? Colors.white).withValues(alpha: 0.03)],
        ),
      ),
      child: child,
    );
    if (!blur) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: box),
    );
  }
}

/// زر أيقونة (الأيقونة أولًا، والاسم صغير تحتها)
class IconAction extends StatelessWidget {
  const IconAction({super.key, required this.icon, this.label, this.onTap, this.color, this.primary = false, this.size = 56, this.onLongPress});
  final IconData icon;
  final String? label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final bool primary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Pressable(
      onTap: enabled
          ? () {
              Hx.tap();
              onTap!();
            }
          : null,
      onLongPress: onLongPress,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                gradient: primary ? C.brand : null,
                color: primary ? null : C.surface2,
                borderRadius: BorderRadius.circular(size * 0.34),
                border: Border.all(color: primary ? Colors.transparent : C.line),
                boxShadow: primary ? <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 6))] : null,
              ),
              child: Icon(icon, color: color ?? (primary ? C.onBrand : C.violetL), size: size * 0.46),
            ),
            if (label != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(label!, style: tx(11, c: C.dim))),
          ],
        ),
      ),
    );
  }
}

/// زر كبير متدرّج
class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.icon, required this.label, this.onTap, this.busy = false, this.danger = false, this.height = 58});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool danger;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    // نص الزر الأحمر (danger) يبقى أبيض في كل الهويات؛ غيره يستعمل لون «فوق العلامة».
    final fg = danger ? Colors.white : C.onBrand;
    return Pressable(
      onTap: enabled
          ? () {
              Hx.light();
              onTap!();
            }
          : null,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: danger ? const LinearGradient(colors: <Color>[Color(0xFFDC2626), Color(0xFFF87171)]) : C.brand,
            borderRadius: BorderRadius.circular(20),
            boxShadow: <BoxShadow>[BoxShadow(color: (danger ? C.bad : C.violet).withValues(alpha: 0.4), blurRadius: 22, offset: const Offset(0, 8))],
          ),
          child: Center(
            child: busy
                ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: fg))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(icon, color: fg, size: 24),
                      const SizedBox(width: 10),
                      Text(label, style: tx(16, w: FontWeight.w600, c: fg)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class Kpi extends StatelessWidget {
  const Kpi({super.key, required this.icon, required this.value, required this.caption, this.color});
  final IconData icon;
  final String value;
  final String caption;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GlassBox(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        radius: 20,
        child: Column(
          children: <Widget>[
            Icon(icon, color: color ?? C.violetL, size: 22),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: tx(18, w: FontWeight.w700))),
            const SizedBox(height: 2),
            Text(caption, style: tx(11, c: C.dim)),
          ],
        ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.violetL;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 13, color: c), const SizedBox(width: 4)],
          Text(text, style: tx(11.5, c: c, w: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// إطار الشاشة: عنوان + شريط النبض + المحتوى
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.st, required this.title, required this.child, this.actions = const <Widget>[], this.back = true});
  final AppState st;
  final String title;
  final Widget child;
  final List<Widget> actions;
  final bool back;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Row(
                children: <Widget>[
                  if (back)
                    IconButton(
                      onPressed: () {
                        Hx.tap();
                        Navigator.of(context).maybePop();
                      },
                      icon: const Icon(Icons.arrow_back_rounded, color: C.text),
                    )
                  else
                    const SizedBox(width: 12),
                  Expanded(child: Text(title, style: tx(19, w: FontWeight.w600))),
                  ...actions,
                ],
              ),
            ),
            PulseStrip(st: st, height: 40),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

Future<T?> showSheet<T>(BuildContext context, Widget Function(BuildContext ctx) builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: C.line),
      ),
      padding: EdgeInsets.fromLTRB(18, 10, 18, 16 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 42, height: 4, decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 14),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

void toast(BuildContext context, String msg, {bool bad = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: bad ? const Color(0xFF7F1D1D) : C.surface3,
        content: Text(msg, style: tx(13.5)),
        duration: const Duration(seconds: 3),
      ),
    );
}
