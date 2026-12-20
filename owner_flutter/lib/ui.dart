import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'haptics.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

String moneyOf(AppState st, double v) => '${money(v)} ${st.currency}';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(text, style: tx(15, w: FontWeight.w600, c: C.dim))),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.hint = '', this.action});
  final IconData icon;
  final String title;
  final String hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 58, color: C.faint),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: tx(16.5, w: FontWeight.w600)),
            if (hint.isNotEmpty) ...<Widget>[const SizedBox(height: 6), Text(hint, textAlign: TextAlign.center, style: tx(13, c: C.dim, h: 1.5))],
            if (action != null) ...<Widget>[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// حقل نصي موحّد بعنوان وأيقونة
class Field extends StatelessWidget {
  const Field({super.key, required this.ctl, required this.label, this.icon, this.number = false, this.phone = false, this.lines = 1, this.ltr = false, this.hint, this.onChanged});
  final TextEditingController ctl;
  final String label;
  final IconData? icon;
  final bool number;
  final bool phone;
  final int lines;
  final bool ltr;
  final String? hint;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final f = TextField(
      controller: ctl,
      maxLines: lines,
      minLines: 1,
      onChanged: onChanged,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : (phone ? TextInputType.phone : (lines > 1 ? TextInputType.multiline : TextInputType.text)),
      inputFormatters: number ? <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,٠-٩٫]'))] : null,
      style: tx(15),
      decoration: InputDecoration(labelText: label, hintText: hint, labelStyle: tx(13.5, c: C.dim), prefixIcon: icon == null ? null : Icon(icon, color: C.violetL, size: 21)),
    );
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: ltr ? Directionality(textDirection: TextDirection.ltr, child: f) : f);
  }
}

Future<bool> confirmBox(BuildContext context, String title, String body, {String ok = 'تأكيد', bool danger = false}) async {
  final r = await showSheet<bool>(context, (ctx) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Icon(danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded, size: 44, color: danger ? C.bad : C.violetL),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: tx(19, w: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(body, textAlign: TextAlign.center, style: tx(13.5, c: C.dim, h: 1.55)),
        const SizedBox(height: 18),
        BigButton(
          icon: danger ? Icons.delete_rounded : Icons.check_rounded,
          label: ok,
          danger: danger,
          onTap: () => Navigator.of(ctx).pop(true),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () {
            Hx.tap();
            Navigator.of(ctx).pop(false);
          },
          child: Text('إلغاء', style: tx(14.5, c: C.dim)),
        ),
      ],
    );
  });
  return r == true;
}

/// شارة حالة صغيرة (نقطة ملوّنة + نص)
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.color, required this.text, this.icon});
  final Color color;
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          icon != null ? Icon(icon, size: 12, color: color) : Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(text, style: tx(11.5, c: color, w: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// رقاقة اختيار (للتصفية والأنواع)
class Chip2 extends StatelessWidget {
  const Chip2({super.key, required this.label, required this.on, required this.onTap, this.icon, this.color = C.violet});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        Hx.tap();
        onTap();
      },
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: 8),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: on ? color.withValues(alpha: 0.22) : C.surface2,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: on ? color : C.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[Icon(icon, size: 16, color: on ? color : C.dim), const SizedBox(width: 6)],
            Text(label, style: tx(12.5, c: on ? C.text : C.dim, w: on ? FontWeight.w600 : FontWeight.w400)),
          ],
        ),
      ),
    );
  }
}

/// زر دائري صغير في أعلى الشاشة
Widget topIcon(IconData icon, VoidCallback onTap, {String? tip}) {
  return IconButton(
    tooltip: tip,
    onPressed: () {
      Hx.tap();
      onTap();
    },
    icon: Icon(icon, color: C.violetL),
  );
}
