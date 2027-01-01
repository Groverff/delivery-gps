import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'aurora.dart';
import 'club_screen.dart';
import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'home.dart' show pushScreen;
import 'invoices_screen.dart';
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

/// يفتح مركز الأدوات الثانوية فوق الشاشة الحالية.
Future<void> showCommandMenu(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'قائمة القيادة',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (ctx, anim, _) => _CommandMenu(host: context),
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
  const _CommandMenu({required this.host});
  final BuildContext host;

  List<_Entry> _entries(AppState st) {
    void push(Widget w) {
      Navigator.of(host).pop();
      pushScreen(host, w);
    }

    return <_Entry>[
      _Entry(Icons.shopping_basket_rounded, 'الطلبات عن بُعد', 'مراجعة وإسناد الطلبات', C.pink, st.newOrders, () => push(const OrdersScreen()), primary: true),
      _Entry(Icons.receipt_long_rounded, 'الفواتير', 'الفواتير والتحصيلات', C.ok, 0, () => push(const InvoicesScreen())),
      _Entry(Icons.local_offer_rounded, 'العروض التجارية', 'الباقات والأسعار الترويجية', C.orange, 0, () => push(const OffersScreen())),
      _Entry(Icons.workspace_premium_rounded, 'نادي الشركاء', 'الولاء والمكافآت', C.purple, 0, () => push(const ClubScreen())),
      _Entry(Icons.qr_code_2_rounded, 'بوابة QR', 'رابط طلبات المحلات', C.info, 0, () => push(const QrCenterScreen())),
      _Entry(Icons.notifications_active_rounded, 'تذكير المحلات', 'مواعيد إعادة الطلب', C.warn, st.dueShops.length, () => push(const DueShopsScreen())),
      _Entry(Icons.report_problem_rounded, 'ملاحظات الوصولات', 'الملاحظات الواردة', C.bad, st.issues.length, () => push(const IssuesScreen())),
      _Entry(Icons.settings_rounded, 'إعدادات النظام', 'الشركة والوثائق والتفضيلات', C.dim, 0, () => push(const SettingsScreen())),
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
                          Text('مركز الأدوات والإدارة', style: tx(11.5, c: C.dim)),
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
                    _QuickStat(icon: Icons.cloud_done_rounded, color: st.online ? C.ok : C.warn, label: 'الاتصال', value: st.online ? 'متصل' : 'دون اتصال', badge: st.online),
                    const SizedBox(width: 8),
                    _QuickStat(icon: Icons.inventory_2_rounded, color: C.warn, label: 'مخزون منخفض', value: '${st.products.where((p) => p.lowStock).length}', badge: st.products.any((p) => p.lowStock)),
                    const SizedBox(width: 8),
                    _QuickStat(icon: Icons.groups_rounded, color: C.info, label: 'العمال النشطون', value: '${st.activeWorkers}/${st.workers.length}', badge: st.activeWorkers > 0),
                  ],
                ),
                const SizedBox(height: 14),
                // ── الشبكة ──
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.75,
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
      scale: 0.97,
      onTap: () {
        Hx.light();
        entry.go();
      },
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        radius: C.rM,
        child: Row(
          children: <Widget>[
            GlowTile(icon: entry.icon, color: entry.color, size: 42, filled: entry.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(entry.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(12, w: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(entry.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(9.5, c: C.faint, h: 1.25)),
                ],
              ),
            ),
            if (entry.badge > 0) ...<Widget>[
              const SizedBox(width: 4),
              PopBadge(count: entry.badge, color: entry.color, textColor: C.onBrand),
            ],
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
