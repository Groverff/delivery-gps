import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'aurora.dart';
import 'club_screen.dart';
import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'home.dart' show pushScreen;
import 'invoices_screen.dart';
import 'map_screen.dart';
import 'offers_screen.dart';
import 'orders_screen.dart';
import 'qr_screen.dart';
import 'settings_screen.dart';
import 'sfx.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

// ─────────────────────────────────────────────────────────────────────────
// قائمة القيادة: لوحة تنقّل كاملة الشاشة تنفتح من زر القائمة في الرئيسية.
// شبكة «بينتو» حديثة ببلاطات مضيئة، شارات حيّة، ودخول متتابع نابض.
// ─────────────────────────────────────────────────────────────────────────

class _Entry {
  const _Entry(this.icon, this.label, this.sub, this.color, this.badge, this.go, {this.primary = false});
  final IconData icon;
  final String label;
  final String sub;
  final Color color;
  final int badge;
  final VoidCallback go;
  final bool primary;
}

/// يفتح قائمة القيادة فوق الشاشة الحالية. onGoTab ينقل بين تبويبات الرئيسية.
Future<void> showCommandMenu(BuildContext context, {required void Function(int) onGoTab}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'قائمة القيادة',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (ctx, anim, _) => _CommandMenu(anim: anim, onGoTab: onGoTab, host: context),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class _CommandMenu extends StatelessWidget {
  const _CommandMenu({required this.anim, required this.onGoTab, required this.host});
  final Animation<double> anim;
  final void Function(int) onGoTab;
  final BuildContext host;

  List<_Entry> _entries(AppState st) {
    void tab(int i) {
      Navigator.of(host).pop();
      onGoTab(i);
    }

    void push(Widget w) {
      Navigator.of(host).pop();
      pushScreen(host, w);
    }

    return <_Entry>[
      _Entry(Icons.favorite_rounded, 'نبضي', 'لوحة المؤشرات الحيّة', C.lime, 0, () => tab(0)),
      _Entry(Icons.groups_rounded, 'العمال', 'الفريق والسيارات', C.info, st.activeWorkers, () => tab(1)),
      _Entry(Icons.storefront_rounded, 'العملاء', 'محلات وديون', C.orange, 0, () => tab(2)),
      _Entry(Icons.inventory_2_rounded, 'المنتجات', 'الأسعار والصور', C.purple, 0, () => tab(3)),
      _Entry(Icons.map_rounded, 'الخريطة الحية', 'تتبّع لحظي', C.lime, 0, () => push(const MapScreen()), primary: true),
      _Entry(Icons.shopping_basket_rounded, 'الطلبات عن بُعد', 'قبول وإسناد', C.pink, st.newOrders, () => push(const OrdersScreen())),
      _Entry(Icons.receipt_long_rounded, 'الفواتير', 'فواتير رسمية وضريبة', C.ok, 0, () => push(const InvoicesScreen())),
      _Entry(Icons.local_offer_rounded, 'العروض', 'باقات وخصومات', C.orange, 0, () => push(const OffersScreen())),
      _Entry(Icons.workspace_premium_rounded, 'نادي الشركاء', 'مستويات ومكافآت', C.purple, 0, () => push(const ClubScreen())),
      _Entry(Icons.qr_code_2_rounded, 'رمز QR', 'طلب عن بُعد', C.info, 0, () => push(const QrCenterScreen())),
      _Entry(Icons.notifications_active_rounded, 'تذكير المحلات', 'حان وقت الطلب', C.warn, st.dueShops.length, () => push(const DueShopsScreen())),
      _Entry(Icons.report_problem_rounded, 'ملاحظات الوصولات', 'من المحلات عليك', C.bad, st.issues.length, () => push(const IssuesScreen())),
      _Entry(Icons.settings_rounded, 'الإعدادات', 'الشركة والضريبة والصوت', C.dim, 0, () => push(const SettingsScreen())),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(host).st;
    final entries = _entries(st);
    final biz = toS((st.settings['business'] is Map ? (st.settings['business'] as Map)['name'] : '') ?? '');
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            onTap: () {
              Hx.tap();
              Navigator.of(context).pop();
            },
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(color: Colors.black.withValues(alpha: 0.62)),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: <Widget>[
                // ── الترويسة: الشعار ثلاثي الأبعاد + اسم المؤسسة ──
                Row(
                  children: <Widget>[
                    _EmblemLogo(size: 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          GradientText(biz.isEmpty ? 'مركز القيادة' : biz, style: tx(19, w: FontWeight.w800)),
                          Text('قائمة القيادة — كل شيء بلمسة', style: tx(11.5, c: C.dim)),
                        ],
                      ),
                    ),
                    Pressable(
                      onTap: () {
                        Hx.tap();
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: C.surface2.withValues(alpha: 0.9), shape: BoxShape.circle, border: Border.all(color: C.glassEdge)),
                        child: const Icon(Icons.close_rounded, color: C.dim, size: 22),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // ── حالة سريعة: ثلاث مؤشرات حيّة ──
                Row(
                  children: <Widget>[
                    _QuickStat(icon: Icons.shopping_basket_rounded, color: C.pink, label: 'طلبات جديدة', value: '${st.newOrders}', badge: st.newOrders > 0),
                    const SizedBox(width: 8),
                    _QuickStat(icon: Icons.report_problem_rounded, color: C.warn, label: 'ملاحظات', value: '${st.issues.length}', badge: st.issues.isNotEmpty),
                    const SizedBox(width: 8),
                    _QuickStat(icon: Icons.groups_rounded, color: C.ok, label: 'على الخط', value: '${st.activeWorkers}/${st.workers.length}', badge: st.activeWorkers > 0),
                  ],
                ),
                const SizedBox(height: 14),
                // ── الشبكة ──
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.92,
                      children: <Widget>[
                        for (var i = 0; i < entries.length; i++) Stagger(index: i, step: 45, child: _MenuTile(entry: entries[i])),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('نبض التوزيع • مركز القيادة', style: tx(10.5, c: C.faint)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickStat extends StatelessWidget {
  const _QuickStat({required this.icon, required this.color, required this.label, required this.value, required this.badge});
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        radius: C.rM,
        child: Row(
          children: <Widget>[
            Icon(icon, size: 15, color: badge ? color : C.faint),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(9.5, c: C.dim)),
                  Text(value, maxLines: 1, style: tx(13.5, w: FontWeight.w800, c: badge ? color : C.text)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.entry});
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.93,
      onTap: () {
        Hx.light();
        entry.go();
      },
      child: GlassPanel(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        radius: C.rM,
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                GlowTile(icon: entry.icon, color: entry.color, size: 42, filled: entry.primary),
                const SizedBox(height: 8),
                Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: tx(11.5, w: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(entry.sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: tx(9, c: C.faint)),
              ],
            ),
            if (entry.badge > 0)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: PopBadge(count: entry.badge, color: entry.color == C.dim ? C.surface3 : entry.color, textColor: entry.color == C.dim ? C.text : C.onBrand),
              ),
          ],
        ),
      ),
    );
  }
}

/// شعار التطبيق: الشارة ثلاثيّة الأبعاد إن وُجدت في الأصول، وإلا بلاطة الشعار الافتراضية.
class _EmblemLogo extends StatelessWidget {
  const _EmblemLogo({this.size = 54});
  final double size;

  @override
  Widget build(BuildContext context) {
    const asset = 'assets/logo/hq_emblem.png';
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        asset,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => GlowTile(icon: Icons.hub_rounded, color: C.lime, size: size, filled: true),
      ),
    );
  }
}
