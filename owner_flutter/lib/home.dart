import 'package:flutter/material.dart';

import 'aurora.dart';
import 'club_screen.dart';
import 'ctx.dart';
import 'dash.dart';
import 'fx.dart';
import 'haptics.dart';
import 'hq_menu.dart';
import 'map_screen.dart';
import 'obento.dart';
import 'omodels.dart';
import 'ops_ui.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'pulse.dart';
import 'sfx.dart';
import 'shops_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'van_screen.dart';
import 'workers_screen.dart';
import 'widgets.dart';

void pushScreen(BuildContext context, Widget w) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  static bool _welcomed = false;

  @override
  void initState() {
    super.initState();
    if (!_welcomed) {
      _welcomed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Sfx.on) showRevGauge(context, label: 'مركز القيادة جاهز', car: true);
      });
    }
  }

  void _go(int i) {
    if (_tab == i) return;
    Hx.tap();
    setState(() => _tab = i);
  }

  Widget _dockItem(IconData icon, String label, int i) {
    final on = _tab == i;
    return Expanded(
      child: Pressable(
        scale: 0.9,
        onTap: () => _go(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 54,
          margin: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            gradient: on ? C.brandSoft : null,
            color: on ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            boxShadow: on ? <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.4), blurRadius: 18, spreadRadius: -4)] : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedScale(
                scale: on ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: Icon(icon, size: 23, color: on ? C.onBrand : C.dim),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOut,
                child: on ? Padding(padding: const EdgeInsets.only(top: 2), child: Text(label, maxLines: 1, style: tx(9.5, c: C.onBrand, w: FontWeight.w800))) : const SizedBox(height: 0),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final Widget body;
    switch (_tab) {
      case 1:
        body = const WorkersTab();
        break;
      case 2:
        body = const ShopsTab();
        break;
      case 3:
        body = const ProductsTab();
        break;
      default:
        body = HomeTab(onTab: _go);
    }
    return Scaffold(
      body: Stack(
        children: <Widget>[
          const AuroraBackground(),
          SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                PulseStrip(st: st, height: 52),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(anim), child: child),
                    ),
                    child: KeyedSubtree(key: ValueKey<int>(_tab), child: body),
                  ),
                ),
              ],
            ),
          ),
          // ── الرصيف السفلي الزجاجي العائم ──
          Positioned(
            left: 14,
            right: 14,
            bottom: 12 + MediaQuery.of(context).padding.bottom * 0.5,
            child: GlassPanel(
              blur: true,
              radius: 32,
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              borderColor: C.glassEdge,
              child: Row(
                children: <Widget>[
                  _dockItem(Icons.favorite_rounded, 'نبضي', 0),
                  _dockItem(Icons.groups_rounded, 'العمال', 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Pressable(
                      scale: 0.9,
                      onTap: () {
                        Hx.light();
                        pushScreen(context, const MapScreen());
                      },
                      child: OrbitRing(
                        size: 62,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            gradient: C.brand,
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.55), blurRadius: 22, offset: const Offset(0, 4))],
                          ),
                          child: const Icon(Icons.map_rounded, color: C.onBrand, size: 26),
                        ),
                      ),
                    ),
                  ),
                  _dockItem(Icons.storefront_rounded, 'العملاء', 2),
                  _dockItem(Icons.inventory_2_rounded, 'المنتجات', 3),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── الرئيسية ─────────────────────────
class _Alert {
  const _Alert(this.icon, this.color, this.title, this.sub, this.onTap);
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final VoidCallback? onTap;
}

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onTab});
  final void Function(int) onTab;

  List<_Alert> _alerts(BuildContext context, AppState st) {
    final out = <_Alert>[];
    for (final op in st.workerDeleted.take(3)) {
      out.add(_Alert(Icons.delete_sweep_rounded, C.bad, wdelTitle(st, op), wdelSub(st, op), () => showWorkerDeletedSheet(context, st, op)));
    }
    if (st.issues.isNotEmpty) {
      final i = st.issues.first;
      final sh = st.shopById(i.shopId);
      out.add(_Alert(Icons.report_problem_rounded, C.warn, '${st.issues.length} ${st.issues.length == 1 ? 'ملاحظة' : 'ملاحظات'} من المحلات على وصولات', '${sh == null ? '' : '${st.placeName(sh)}: '}${i.note}', () => pushScreen(context, const IssuesScreen())));
    }
    for (final w in st.workers) {
      if (!w.active) continue;
      final s = st.statusOf(w);
      final l = st.liveOf(w.id);
      if (s.kind == 'lost' && l != null) {
        out.add(_Alert(Icons.signal_cellular_connected_no_internet_0_bar_rounded, C.bad, 'انقطعت إشارة ${w.name}', 'آخر ظهور ${agoOf(l.ts)}', () => pushScreen(context, WorkerScreen(id: w.id))));
      } else if (s.kind == 'late' && l != null) {
        out.add(_Alert(Icons.signal_cellular_alt_2_bar_rounded, C.warn, 'إشارة ${w.name} ضعيفة', 'آخر ظهور ${agoOf(l.ts)}', () => pushScreen(context, WorkerScreen(id: w.id))));
      }
    }
    for (final w in st.workers) {
      if (w.active && !w.linked) {
        out.add(_Alert(Icons.link_off_rounded, C.warn, '${w.name} لم يربط جهازه بعد', 'أعطه الرمز ${w.code.isEmpty ? '' : w.code} ليدخل بتطبيق العامل', () => pushScreen(context, WorkerScreen(id: w.id))));
      }
    }
    if (!st.vansMissing && st.products.isNotEmpty) {
      for (final w in st.workers) {
        if (w.active && w.linked && st.vans.containsKey(w.id) && st.vanKinds(w.id) == 0) {
          out.add(_Alert(Icons.inventory_2_outlined, C.warn, 'سيارة ${w.name} فارغة', 'حدّد كمية كل منتج في سيارته ليتمكّن من البيع', () => pushScreen(context, VanScreen(workerId: w.id))));
        }
      }
    }
    final low = st.products.where((p) => p.lowStock).toList();
    if (low.isNotEmpty) {
      out.add(_Alert(Icons.production_quantity_limits_rounded, C.warn, '${low.length} منتجات قاربت على النفاد', low.take(3).map((e) => e.name).join('، '), () => onTab(3)));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final biz = toS((st.settings['business'] is Map ? (st.settings['business'] as Map)['name'] : '') ?? '');
        final today = st.salesToday;
        final alerts = _alerts(context, st);
        return VehicleRefresh(
          car: true,
          onRefresh: () async {
            await st.sync();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: <Widget>[
              Row(
                children: <Widget>[
                  // زر قائمة القيادة — المدخل الجديد لكل التطبيق
                  Pressable(
                    scale: 0.9,
                    onTap: () {
                      Hx.light();
                      Sfx.pop();
                      showCommandMenu(context);
                    },
                    child: const GlowTile(icon: Icons.grid_view_rounded, color: C.lime, size: 46),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        GradientText(biz.isEmpty ? 'مركز القيادة' : biz, maxLines: 1, style: tx(21, w: FontWeight.w800)),
                        Text(_dateLine(), style: tx(12, c: C.dim)),
                      ],
                    ),
                  ),
                  _SyncChip(st: st),
                ],
              ),
              const SizedBox(height: 10),
              if (st.lastError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassBox(tint: C.bad, radius: 16, padding: const EdgeInsets.all(12), child: Row(children: <Widget>[const Icon(Icons.error_outline_rounded, color: C.bad, size: 20), const SizedBox(width: 8), Expanded(child: Text(st.lastError!, style: tx(12.5, c: C.text, h: 1.4)))])),
                ),
              if (st.newOrders > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DCard(
                    glow: true,
                    radius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    onTap: () => pushScreen(context, const OrdersScreen()),
                    child: Row(
                      children: <Widget>[
                        const GlowTile(icon: Icons.shopping_basket_rounded, color: C.pink, size: 44),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text('${st.newOrders} ${st.newOrders == 1 ? 'طلب جديد' : 'طلبات جديدة'} من المحلات', style: tx(15, w: FontWeight.w700)), Text('بانتظار قبولك وإسنادها لعامل', style: tx(12, c: C.dim))])),
                        const LivePill('جديد'),
                      ],
                    ),
                  ),
                ),
              if (st.dueShops.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DCard(
                    radius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    onTap: () => pushScreen(context, const DueShopsScreen()),
                    child: Row(
                      children: <Widget>[
                        const GlowTile(icon: Icons.notifications_active_rounded, color: C.warn, size: 44),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text('${st.dueShops.length} ${st.dueShops.length == 1 ? 'محل' : 'محلات'} حان وقت تذكيرها', style: tx(15, w: FontWeight.w700)), Text('تأخّرت عن وتيرة شرائها المعتادة', style: tx(12, c: C.dim))])),
                        const Icon(Icons.chevron_left_rounded, color: C.faint),
                      ],
                    ),
                  ),
                ),
              OwnerBento(st: st, onTab: onTab),
              if (st.balancesMissing)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Row(children: <Widget>[const Icon(Icons.info_outline_rounded, color: C.warn, size: 20), const SizedBox(width: 8), Expanded(child: Text('لإظهار الديون شغّل ملف migrate-003-balances.sql مرة واحدة في Supabase.', style: tx(12.5, h: 1.45)))])),
                ),
              if (st.vansMissing)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Row(children: <Widget>[const Icon(Icons.info_outline_rounded, color: C.warn, size: 20), const SizedBox(width: 8), Expanded(child: Text('شغّل ملفي migrate-005-van.sql ثم migrate-006-vanset.sql مرة واحدة في Supabase.', style: tx(12.5, h: 1.45)))])),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  IconAction(icon: Icons.person_add_alt_1_rounded, label: 'إضافة عامل', onTap: () => pushScreen(context, const WorkerFormScreen())),
                  IconAction(icon: Icons.add_business_rounded, label: 'إضافة محل', onTap: () => pushScreen(context, const ShopFormScreen())),
                  IconAction(icon: Icons.add_photo_alternate_rounded, label: 'إضافة منتج', onTap: () => pushScreen(context, const ProductFormScreen())),
                  IconAction(icon: Icons.shopping_basket_rounded, label: 'الطلبات', primary: true, onTap: () => pushScreen(context, const OrdersScreen())),
                ],
              ),
              if (alerts.isNotEmpty) ...<Widget>[
                const SectionTitle('تنبيهات'),
                for (final a in alerts.take(6)) _alertTile(a),
              ],
              SectionTitle('سجل النشاط', trailing: Text('${st.ops.length} عملية', style: tx(11.5, c: C.dim))),
              const SizedBox(height: 2),
              if (st.ops.isEmpty)
                Padding(padding: const EdgeInsets.all(16), child: Text('لا توجد عمليات في آخر يومين.', textAlign: TextAlign.center, style: tx(13, c: C.dim)))
              else ...<Widget>[
                Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text('افتح العملية لمراجعة تفاصيلها وسجلها.', style: tx(11.5, c: C.faint))),
                for (final o in st.ops.take(10)) OpTile(op: o, st: st),
              ],
            ],
          ),
        );
      },
    );
  }

  String _dateLine() {
    const days = <String>['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    final d = DateTime.now().toUtc().add(kTz);
    return '${days[d.weekday - 1]} ${dmy(d)}';
  }

  Widget _alertTile(_Alert a) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: a.onTap,
        child: GlassBox(
          tint: a.color,
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(a.icon, color: a.color, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(a.title, style: tx(13.5, w: FontWeight.w600)),
                    if (a.sub.isNotEmpty) Text(a.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: C.faint),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncChip extends StatelessWidget {
  const _SyncChip({required this.st});
  final AppState st;

  @override
  Widget build(BuildContext context) {
    IconData icon = Icons.cloud_done_rounded;
    Color col = C.ok;
    if (st.syncing) {
      icon = Icons.sync_rounded;
      col = C.violetL;
    } else if (!st.online) {
      icon = Icons.cloud_off_rounded;
      col = C.warn;
    }
    return Pressable(
      scale: 0.88,
      onTap: () {
        Hx.tap();
        st.sync();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: col.withValues(alpha: 0.13),
          shape: BoxShape.circle,
          border: Border.all(color: col.withValues(alpha: 0.3)),
          boxShadow: <BoxShadow>[BoxShadow(color: col.withValues(alpha: 0.18), blurRadius: 12, spreadRadius: -4)],
        ),
        child: Icon(icon, size: 18, color: col),
      ),
    );
  }
}
