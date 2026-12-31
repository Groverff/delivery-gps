import 'package:flutter/material.dart';

import 'ctx.dart';
import 'club_screen.dart';
import 'cmd.dart';
import 'dash.dart';
import 'fx.dart';
import 'haptics.dart';
import 'invoices_screen.dart';
import 'map_screen.dart';
import 'obento.dart';
import 'omodels.dart';
import 'ops_ui.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'pulse.dart';
import 'settings_screen.dart';
import 'sfx.dart';
import 'shops_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'van_screen.dart';
import 'widgets.dart';
import 'workers_screen.dart';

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
        onTap: () => _go(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: on ? C.violet.withValues(alpha: 0.13) : Colors.transparent, borderRadius: BorderRadius.circular(24)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: on ? 27 : 24, color: on ? C.glow : C.dim),
              const SizedBox(height: 3),
              AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 200), child: Text(label, style: tx(10.5, c: C.glow, w: FontWeight.w600))),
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
          SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                PulseStrip(st: st, height: 52),
                Expanded(child: body),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12 + MediaQuery.of(context).padding.bottom * 0.5,
            child: GlassBox(
              blur: true,
              radius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              tint: C.violet,
              child: Row(
                children: <Widget>[
                  _dockItem(Icons.favorite_rounded, 'نبضي', 0),
                  _dockItem(Icons.groups_rounded, 'العمال', 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Pressable(
                      onTap: () {
                        Hx.light();
                        pushScreen(context, const MapScreen());
                      },
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(gradient: C.brand, shape: BoxShape.circle, boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.6), blurRadius: 20, offset: const Offset(0, 4))]),
                        child: const Icon(Icons.map_rounded, color: C.onBrand, size: 28),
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
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onTab});
  final void Function(int) onTab;

  List<QItem> _alerts(BuildContext context, AppState st) {
    final out = <QItem>[];
    for (final op in st.workerDeleted.take(3)) {
      out.add(QItem(Sev.warning, Icons.delete_sweep_rounded, wdelTitle(st, op), wdelSub(st, op), () => showWorkerDeletedSheet(context, st, op)));
    }
    if (st.issues.isNotEmpty) {
      final i = st.issues.first;
      final sh = st.shopById(i.shopId);
      out.add(QItem(Sev.warning, Icons.report_problem_rounded, '${st.issues.length} ${st.issues.length == 1 ? 'ملاحظة' : 'ملاحظات'} من المحلات على وصولات', '${sh == null ? '' : '${st.placeName(sh)}: '}${i.note}', () => pushScreen(context, const IssuesScreen())));
    }
    for (final w in st.workers) {
      if (!w.active) continue;
      final s = st.statusOf(w);
      final l = st.liveOf(w.id);
      if (s.kind == 'lost' && l != null) {
        out.add(QItem(Sev.critical, Icons.signal_cellular_connected_no_internet_0_bar_rounded, 'انقطعت إشارة ${w.name}', 'آخر ظهور ${agoOf(l.ts)}', () => pushScreen(context, WorkerScreen(id: w.id))));
      } else if (s.kind == 'late' && l != null) {
        out.add(QItem(Sev.info, Icons.signal_cellular_alt_2_bar_rounded, 'إشارة ${w.name} ضعيفة', 'آخر ظهور ${agoOf(l.ts)}', () => pushScreen(context, WorkerScreen(id: w.id))));
      }
    }
    for (final w in st.workers) {
      if (w.active && !w.linked) {
        out.add(QItem(Sev.info, Icons.link_off_rounded, '${w.name} لم يربط جهازه بعد', 'أعطه الرمز ${w.code.isEmpty ? '' : w.code} ليدخل بتطبيق العامل', () => pushScreen(context, WorkerScreen(id: w.id))));
      }
    }
    if (!st.vansMissing && st.products.isNotEmpty) {
      for (final w in st.workers) {
        if (w.active && w.linked && st.vans.containsKey(w.id) && st.vanKinds(w.id) == 0) {
          final onShift = const <String>['moving', 'live', 'late'].contains(st.statusOf(w).kind);
          out.add(QItem(onShift ? Sev.critical : Sev.warning, Icons.inventory_2_outlined, onShift ? '${w.name} على الخط وسيارته فارغة' : 'سيارة ${w.name} فارغة', 'حدّد كمية كل منتج في سيارته ليتمكّن من البيع', () => pushScreen(context, VanScreen(workerId: w.id))));
        }
      }
    }
    final low = st.products.where((p) => p.lowStock).toList();
    if (low.isNotEmpty) {
      out.add(QItem(Sev.warning, Icons.production_quantity_limits_rounded, '${low.length} منتجات قاربت على النفاد', low.take(3).map((e) => e.name).join('، '), () => onTab(3)));
    }
    if (!st.balancesMissing && st.totalDebts > 0) {
      String? topId;
      var topV = 0.0;
      st.balances.forEach((id, b) {
        if (b > topV) {
          topV = b;
          topId = id;
        }
      });
      final top = topId == null ? null : st.shopById(topId!);
      if (top != null) {
        out.add(QItem(Sev.info, Icons.account_balance_wallet_rounded, 'أكبر دين: ${st.placeName(top)}', '${money(topV)} ${st.currency} من أصل ${money(st.totalDebts)} ${st.currency}', () => onTab(2)));
      }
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
        final recent = st.ops.take(10).toList();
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(biz.isEmpty ? 'مركز القيادة' : biz, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(22, w: FontWeight.w700)),
                        Text(_dateLine(), style: tx(12.5, c: C.dim)),
                      ],
                    ),
                  ),
                  _SyncChip(st: st),
                  const SizedBox(width: 6),
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      topIcon(Icons.shopping_basket_rounded, () => pushScreen(context, const OrdersScreen()), tip: 'الطلبات عن بُعد'),
                      PositionedDirectional(top: 0, end: 0, child: PopBadge(count: st.newOrders, color: C.lime)),
                    ],
                  ),
                  const SizedBox(width: 2),
                  topIcon(Icons.receipt_long_rounded, () => pushScreen(context, const InvoicesScreen()), tip: 'الفواتير'),
                  const SizedBox(width: 4),
                  topIcon(Icons.settings_rounded, () => pushScreen(context, const SettingsScreen())),
                ],
              ),
              const SizedBox(height: 12),
              StatStrip(items: _stats(context, st)),
              const SizedBox(height: 12),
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
                        const Icon(Icons.shopping_basket_rounded, color: C.lime, size: 26),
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
                        const Icon(Icons.notifications_active_rounded, color: C.warn, size: 26),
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
                  IconAction(icon: Icons.person_add_alt_1_rounded, label: 'عامل جديد', onTap: () => pushScreen(context, const WorkerFormScreen())),
                  IconAction(icon: Icons.add_business_rounded, label: 'عميل جديد', onTap: () => pushScreen(context, const ShopFormScreen())),
                  IconAction(icon: Icons.add_photo_alternate_rounded, label: 'منتج جديد', onTap: () => pushScreen(context, const ProductFormScreen())),
                  IconAction(icon: Icons.map_rounded, label: 'الخريطة', primary: true, onTap: () => pushScreen(context, const MapScreen())),
                ],
              ),
              AlertQueue(items: alerts),
              SectionTitle('العمال الآن', trailing: GestureDetector(onTap: () => onTab(1), child: Text('الكل', style: tx(12.5, c: C.violetL)))),
              if (st.workers.isEmpty)
                GlassBox(child: EmptyState(icon: Icons.groups_rounded, title: 'لا يوجد عمال بعد', hint: 'أضف أول عامل ثم أعطه رمز الدخول', action: SizedBox(width: 200, child: BigButton(icon: Icons.person_add_rounded, label: 'إضافة عامل', height: 48, onTap: () => pushScreen(context, const WorkerFormScreen())))))
              else
                for (final w in st.workers.take(8)) WorkerCard(w: w, st: st),
              const SectionTitle('آخر العمليات'),
              if (st.ops.isEmpty)
                Padding(padding: const EdgeInsets.all(16), child: Text('لا توجد عمليات في آخر يومين.', textAlign: TextAlign.center, style: tx(13, c: C.dim)))
              else ...<Widget>[
                Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text('اضغط على أي عملية لعرض تفاصيلها أو حذفها إن كانت خاطئة.', style: tx(11.5, c: C.faint))),
                for (var i = 0; i < recent.length; i++)
                  RailItem(first: i == 0, last: i == recent.length - 1, dot: recent[i].isSale ? C.glow : C.ok, child: OpTile(op: recent[i], st: st)),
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

  List<StatPillData> _stats(BuildContext context, AppState st) {
    final act = st.workers.where((w) => w.active).length;
    final tot = st.totalToday;
    final pct = tot <= 0 ? 0 : (st.collectedToday / tot * 100).round().clamp(0, 999);
    return <StatPillData>[
      StatPillData(Icons.sensors_rounded, 'على الخط', '${st.activeWorkers}/$act', color: C.ok, onTap: () => onTab(1)),
      StatPillData(Icons.receipt_long_rounded, 'عمليات اليوم', '${st.salesToday.length}'),
      StatPillData(Icons.payments_rounded, 'التحصيل', '$pct%', color: pct >= 70 ? C.ok : C.warn),
      StatPillData(Icons.shopping_basket_rounded, 'طلبات جديدة', '${st.newOrders}', color: st.newOrders > 0 ? C.lime : C.dim, onTap: () => pushScreen(context, const OrdersScreen())),
      StatPillData(Icons.account_balance_wallet_rounded, 'مدينون', '${st.debtors}', color: C.warn, onTap: () => onTab(2)),
      StatPillData(Icons.notifications_active_rounded, 'تذكيرات', '${st.dueShops.length}', color: C.violetL, onTap: st.dueShops.isEmpty ? null : () => pushScreen(context, const DueShopsScreen())),
    ];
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
      onTap: () {
        Hx.tap();
        st.sync();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Icon(icon, size: 18, color: col),
      ),
    );
  }
}
