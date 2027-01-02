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

/// بطاقة «الفحم»: سطح رمادي داكن بحافة رفيعة (بلا توهّج ولا تمويه).
/// tint يلوّن الخلفية والحافة بخفّة — يُستعمل للتنبيهات والحالات (كهرماني/أحمر/أخضر).
/// blur محفوظ للتوافق: يجعل السطح شبه معتم فقط (للبطاقات فوق الخريطة).
class GlassBox extends StatelessWidget {
  const GlassBox({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.radius = 16, this.blur = false, this.tint});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final r = radius > 18 ? 18.0 : radius;
    final base = blur ? C.surface2.withValues(alpha: 0.95) : C.surface2;
    final t = tint;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: t == null ? base : Color.alphaBlend(t.withValues(alpha: 0.10), base),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: t == null ? C.line : t.withValues(alpha: 0.30)),
      ),
      child: child,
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
                borderRadius: BorderRadius.circular(size * 0.28),
                border: Border.all(color: primary ? Colors.transparent : C.line),
              ),
              child: Icon(icon, color: color ?? (primary ? C.onBrand : C.violetL), size: size * 0.44),
            ),
            if (label != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(label!, style: tx(11, c: C.dim))),
          ],
        ),
      ),
    );
  }
}

/// زر كبير: كريمي مسطّح بنص داكن (الزر الرئيسي)، أو أحمر للإجراءات الخطرة.
class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.icon, required this.label, this.onTap, this.busy = false, this.danger = false, this.height = 54});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool danger;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final fg = danger ? Colors.white : C.onBrand;
    return Pressable(
      scale: 0.97,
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
            gradient: danger ? null : C.brand,
            color: danger ? const Color(0xFFD64545) : null,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child: busy
                ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(icon, color: fg, size: 21),
                      const SizedBox(width: 9),
                      Text(label, style: tx(15, w: FontWeight.w700, c: fg)),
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
    final c = color ?? C.violetL;
    return Expanded(
      child: GlassBox(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        radius: 14,
        child: Column(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, color: c, size: 17),
            ),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: tx(17, w: FontWeight.w700))),
            const SizedBox(height: 2),
            Text(caption, style: tx(10.5, c: C.dim)),
          ],
        ),
      ),
    );
  }
}

/// شارة صغيرة بحافة رفيعة (كهرماني «تحذير»، أحمر «حرج»، أخضر «تم»…).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.violetL;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 12.5, color: c), const SizedBox(width: 4)],
          Text(text, style: tx(11, c: c, w: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// شعار ACH داخل التطبيق (صورة دائرية شفافة). يرجع لأيقونة إن لم يُعثر على الملف.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        size > 110 ? 'assets/brand/logo.png' : 'assets/brand/logo_small.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (BuildContext c, Object e, StackTrace? st) => Icon(Icons.local_shipping_rounded, color: C.violetL, size: size * 0.6),
      ),
    );
  }
}

/// شريط التنقّل السفلي: لوح فحمي مسطّح بحافة رفيعة (يطفو فوق المحتوى).
class DockBar extends StatelessWidget {
  const DockBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: C.surface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.line),
        boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Row(children: children),
    );
  }
}

class DockItem extends StatelessWidget {
  const DockItem({super.key, required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Pressable(
        scale: 0.95,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: on ? C.violet.withValues(alpha: 0.13) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? C.violet.withValues(alpha: 0.22) : Colors.transparent),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 22, color: on ? C.violetL : C.dim),
              const SizedBox(height: 3),
              Text(label, style: tx(10.5, c: on ? C.violetL : C.dim, w: on ? FontWeight.w600 : FontWeight.w400)),
            ],
          ),
        ),
      ),
    );
  }
}

/// الزر الأوسط في الشريط (الخريطة): مربّع مدوّر كريمي.
class DockFab extends StatelessWidget {
  const DockFab({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Pressable(
        scale: 0.92,
        onTap: onTap,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(gradient: C.brand, borderRadius: BorderRadius.circular(16)),
          child: Icon(icon, color: C.onBrand, size: 26),
        ),
      ),
    );
  }
}

/// إطار الشاشة: عنوان + شريط النبض + المحتوى
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({super.key, required this.st, required this.title, required this.child, this.actions = const <Widget>[], this.back = true, this.subtitle});
  final AppState st;
  final String title;
  final String? subtitle;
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(title, style: tx(18, w: FontWeight.w700)),
                        if (subtitle != null) Text(subtitle!, style: tx(11.5, c: C.dim)),
                      ],
                    ),
                  ),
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
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: C.line),
      ),
      padding: EdgeInsets.fromLTRB(18, 10, 18, 16 + MediaQuery.of(ctx).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 36, height: 4, decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 14),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}

// ───────────────────── إشعار «الجزيرة» (يحلّ محلّ الرسالة السفلية) ─────────────────────

OverlayEntry? _islandEntry;

/// رسالة قصيرة تنزلق من أعلى الشاشة على شكل حبّة داكنة (مثل Dynamic Island).
/// إن لم تتوفر طبقة عرض (Overlay) ترجع للرسالة السفلية القديمة.
void toast(BuildContext context, String msg, {bool bad = false}) {
  final ov = Overlay.maybeOf(context, rootOverlay: true);
  if (ov == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: bad ? const Color(0xFF2D2020) : C.surface3,
          content: Text(msg, style: tx(13.5, c: bad ? C.bad : C.text)),
          duration: const Duration(seconds: 3),
        ),
      );
    return;
  }
  final old = _islandEntry;
  _islandEntry = null;
  if (old != null) old.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _IslandToast(
      msg: msg,
      bad: bad,
      onDone: () {
        if (identical(_islandEntry, entry)) {
          _islandEntry = null;
          entry.remove();
        }
      },
    ),
  );
  _islandEntry = entry;
  ov.insert(entry);
  if (bad) {
    Hx.tap();
  }
}

class _IslandToast extends StatefulWidget {
  const _IslandToast({required this.msg, required this.bad, required this.onDone});
  final String msg;
  final bool bad;
  final VoidCallback onDone;

  @override
  State<_IslandToast> createState() => _IslandToastState();
}

class _IslandToastState extends State<_IslandToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future<void>.delayed(const Duration(milliseconds: 2800), () async {
      if (!mounted) return;
      await _c.reverse();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.bad ? C.bad : C.violetL;
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _c,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.55, end: 1.0).animate(curved),
              alignment: Alignment.topCenter,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: const Color(0xFF050505),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: col.withValues(alpha: 0.35)),
                  boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 20, offset: const Offset(0, 6))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(widget.bad ? Icons.error_rounded : Icons.check_circle_rounded, color: col, size: 20),
                    const SizedBox(width: 9),
                    Flexible(child: Text(widget.msg, maxLines: 3, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w500, h: 1.3, c: C.text))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────── HUD: أيقونة كبيرة وسط الشاشة تختفي ─────────────────────

OverlayEntry? _hudEntry;

/// شارة مربّعة في وسط الشاشة (أيقونة + كلمة) تظهر لحظة ثم تتلاشى — لتأكيد إجراء سريع.
void showHud(BuildContext context, IconData icon, String label, {Color? color}) {
  final ov = Overlay.maybeOf(context, rootOverlay: true);
  if (ov == null) return;
  final old = _hudEntry;
  _hudEntry = null;
  if (old != null) old.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Hud(
      icon: icon,
      label: label,
      color: color ?? C.violetL,
      onDone: () {
        if (identical(_hudEntry, entry)) {
          _hudEntry = null;
          entry.remove();
        }
      },
    ),
  );
  _hudEntry = entry;
  ov.insert(entry);
}

class _Hud extends StatefulWidget {
  const _Hud({required this.icon, required this.label, required this.color, required this.onDone});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onDone;

  @override
  State<_Hud> createState() => _HudState();
}

class _HudState extends State<_Hud> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1250));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final v = _c.value;
              final pop = v < 0.2 ? Curves.easeOutBack.transform(v / 0.2) : 1.0;
              final fade = v > 0.72 ? 1 - (v - 0.72) / 0.28 : 1.0;
              return Opacity(opacity: fade.clamp(0.0, 1.0), child: Transform.scale(scale: 0.7 + 0.3 * pop, child: child));
            },
            child: Container(
              width: 128,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF0E0E0F).withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: C.line),
                boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 30)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(widget.icon, color: widget.color, size: 44),
                  const SizedBox(height: 10),
                  Text(widget.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13, w: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────── قائمة إجراءات سفلية بأسلوب iOS ─────────────────────

class SheetAction {
  const SheetAction(this.icon, this.label, this.onTap, {this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// قائمة إجراءات: كتلة أزرار مفصولة بخطوط رفيعة + زر «إلغاء» منفصل في الأسفل.
Future<void> showActionSheet(BuildContext context, {String? title, required List<SheetAction> actions}) {
  return showSheet<void>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (title != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(title, textAlign: TextAlign.center, style: tx(12.5, c: C.dim))),
        Container(
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Column(
            children: <Widget>[
              for (var i = 0; i < actions.length; i++) ...<Widget>[
                if (i > 0) Container(height: 1, color: C.line),
                Pressable(
                  scale: 0.99,
                  onTap: () {
                    Navigator.pop(ctx);
                    actions[i].onTap();
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: <Widget>[
                        Icon(actions[i].icon, size: 21, color: actions[i].danger ? C.bad : C.violetL),
                        const SizedBox(width: 12),
                        Expanded(child: Text(actions[i].label, style: tx(15, w: FontWeight.w600, c: actions[i].danger ? C.bad : C.text))),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Pressable(
          scale: 0.98,
          onTap: () => Navigator.pop(ctx),
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
            child: Text('إلغاء', style: tx(15, w: FontWeight.w700)),
          ),
        ),
      ],
    ),
  );
}
