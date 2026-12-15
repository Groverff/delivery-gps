import 'package:flutter/material.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'map_screen.dart';
import 'models.dart';
import 'pulse.dart';
import 'receipt_screen.dart';
import 'sell.dart';
import 'settings.dart';
import 'shops.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

/// الهيكل الرئيسي: شريط النبض أعلى الشاشة، المحتوى، وشريط تنقل عائم بأيقونات.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Ctx.of(context).tracker.apply();
    });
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
    final c = Ctx.of(context);
    final st = c.st;
    final Widget body;
    switch (_tab) {
      case 1:
        body = const ShopsTab();
        break;
      case 2:
        body = const VanTab();
        break;
      case 3:
        body = const HistoryTab();
        break;
      default:
        body = const HomeTab();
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
                  _dockItem(Icons.storefront_rounded, 'المحلات', 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Pressable(
                      onTap: () {
                        Hx.light();
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapScreen()));
                      },
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(gradient: C.brand, shape: BoxShape.circle, boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.6), blurRadius: 20, offset: const Offset(0, 4))]),
                        child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 28),
                      ),
                    ),
                  ),
                  _dockItem(Icons.inventory_2_rounded, 'سيارتي', 2),
                  _dockItem(Icons.receipt_long_rounded, 'السجل', 3),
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
  const HomeTab({super.key});

  Shop? _next(AppState st) {
    // 1) أول مهمة من خطة المالك لم تُنجَز
    for (final t in st.tasks) {
      if ((t['status'] ?? 'todo') == 'todo') {
        final s = st.shopById(toS(t['shopId']));
        if (s != null) return s;
      }
    }
    // 2) أقرب محل لم يُزَر اليوم
    final visited = st.salesToday.map((s) => s.shopId).toSet();
    final cand = st.shops.where((s) => s.hasLocation && !visited.contains(s.id)).toList();
    if (cand.isEmpty) return null;
    final f = st.lastFix.value;
    if (f == null) return cand.first;
    final order = bestOrder(f.lat, f.lng, cand.map((s) => GeoPt(s.id, s.lat, s.lng)).toList());
    return st.shopById(order.first);
  }

  Future<void> _toggleShift(BuildContext context) async {
    final c = Ctx.of(context);
    final st = c.st;
    if (!st.shiftOn) {
      await st.setShift(true);
      await c.tracker.apply();
      Hx.heartbeat();
      if (c.tracker.problem != null && context.mounted) {
        toast(context, c.tracker.problem == 'service_off' ? 'شغّل خدمة الموقع (GPS) في الهاتف' : 'اسمح للتطبيق بالوصول إلى الموقع', bad: true);
      }
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: C.surface2,
          title: Text('إنهاء الدوام؟', style: tx(18, w: FontWeight.w600)),
          content: Text('سيتوقف تسجيل مسارك.', style: tx(14, c: C.dim)),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('رجوع', style: tx(14, c: C.dim))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('إنهاء', style: tx(14, c: C.bad, w: FontWeight.w600))),
          ],
        ),
      );
      if (ok == true) {
        await st.setShift(false);
        await c.tracker.apply();
        Hx.tap();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final next = _next(st);
        final f = st.lastFix.value;
        final dist = (next != null && f != null) ? hav(f.lat, f.lng, next.lat, next.lng) : null;
        final on = st.shiftOn;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('أهلًا ${st.workerName}', style: tx(21, w: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(dmy(DateTime.now()), style: tx(12.5, c: C.dim)),
                    ],
                  ),
                ),
                _SyncChip(st: st),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                  icon: const Icon(Icons.settings_rounded, color: C.dim),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassBox(
              tint: on ? C.ok : null,
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.ok : C.faint, boxShadow: on ? <BoxShadow>[BoxShadow(color: C.ok.withValues(alpha: 0.7), blurRadius: 10)] : null),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(on ? 'الدوام نشط — مسارك يُسجَّل' : 'الدوام متوقف', style: tx(14.5, w: FontWeight.w600))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BigButton(
                    icon: on ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    label: on ? 'إنهاء الدوام' : 'بدء الدوام',
                    danger: on,
                    onTap: () => _toggleShift(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Kpi(icon: Icons.receipt_long_rounded, value: '${st.salesToday.length}', caption: 'توصيلة'),
                const SizedBox(width: 10),
                Kpi(icon: Icons.sell_rounded, value: money(st.soldToday), caption: 'مبيعات ${st.currency}'),
                const SizedBox(width: 10),
                Kpi(icon: Icons.payments_rounded, value: money(st.cashToday), caption: 'نقدًا ${st.currency}', color: C.ok),
              ],
            ),
            const SizedBox(height: 16),
            Text('المحطة التالية', style: tx(14, c: C.dim, w: FontWeight.w600)),
            const SizedBox(height: 8),
            if (next == null)
              GlassBox(child: Row(children: <Widget>[const Icon(Icons.check_circle_rounded, color: C.ok), const SizedBox(width: 10), Text('لا محطات متبقية', style: tx(14))]))
            else
              GlassBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(Icons.storefront_rounded, color: C.glow, size: 26),
                        const SizedBox(width: 10),
                        Expanded(child: Text(next.name, style: tx(17, w: FontWeight.w600))),
                        if (dist != null) Tag(distStr(dist), icon: Icons.near_me_rounded),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Builder(builder: (_) {
                      final b = st.balanceOf(next.id);
                      return Row(children: <Widget>[if (b > 0) Tag('عليه ${money(b)} ${st.currency}', color: C.warn, icon: Icons.account_balance_wallet_outlined)]);
                    }),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: <Widget>[
                        IconAction(
                          icon: Icons.navigation_rounded,
                          label: 'توجّه',
                          primary: true,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapScreen(destination: next))),
                        ),
                        IconAction(icon: Icons.shopping_cart_rounded, label: 'بيع', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellScreen(shop: next)))),
                        IconAction(icon: Icons.payments_rounded, label: 'تحصيل', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CollectScreen(shop: next)))),
                        IconAction(icon: Icons.more_horiz_rounded, label: 'المزيد', onTap: () => showShopSheet(context, next)),
                      ],
                    ),
                  ],
                ),
              ),
            if (st.tasks.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Text('خطة اليوم', style: tx(14, c: C.dim, w: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final t in st.tasks)
                Builder(builder: (_) {
                  final s = st.shopById(toS(t['shopId']));
                  final done = t['status'] == 'done';
                  if (s == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Pressable(
                      onTap: () => showShopSheet(context, s),
                      onLongPress: () {
                        Hx.heartbeat();
                        st.setTaskStatus(toS(t['id']), done ? 'todo' : 'done');
                      },
                      child: GlassBox(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: <Widget>[
                            Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: done ? C.ok : C.faint),
                            const SizedBox(width: 10),
                            Expanded(child: Text(s.name, style: tx(14.5, c: done ? C.dim : C.text))),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ],
        );
      },
    );
  }
}

class _SyncChip extends StatelessWidget {
  const _SyncChip({required this.st});
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final pend = st.pendingCount;
    IconData icon = Icons.cloud_done_rounded;
    Color col = C.ok;
    String txt = '';
    if (st.syncing) {
      icon = Icons.sync_rounded;
      col = C.violetL;
    } else if (!st.online) {
      icon = Icons.cloud_off_rounded;
      col = C.warn;
      txt = pend > 0 ? '$pend' : '';
    } else if (pend > 0) {
      icon = Icons.cloud_upload_rounded;
      col = C.warn;
      txt = '$pend';
    }
    return Pressable(
      onTap: () {
        Hx.tap();
        st.sync();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Row(children: <Widget>[Icon(icon, size: 18, color: col), if (txt.isNotEmpty) ...<Widget>[const SizedBox(width: 4), Text(txt, style: tx(12, c: col, w: FontWeight.w600))]]),
      ),
    );
  }
}

// ───────────────────────── سيارتي ─────────────────────────
class VanTab extends StatelessWidget {
  const VanTab({super.key});

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final rows = st.products.map((p) => MapEntry<Product, double>(p, st.vanQty(p.id))).where((e) => e.value != 0).toList();
        rows.sort((a, b) => a.key.company.compareTo(b.key.company));
        var value = 0.0;
        for (final e in rows) {
          value += e.value * e.key.price;
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: <Widget>[
            Text('بضاعة سيارتي', style: tx(21, w: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Kpi(icon: Icons.inventory_2_rounded, value: '${rows.length}', caption: 'صنف'),
                const SizedBox(width: 10),
                Kpi(icon: Icons.account_balance_wallet_rounded, value: money(value), caption: 'القيمة ${st.currency}'),
              ],
            ),
            const SizedBox(height: 14),
            if (rows.isEmpty)
              GlassBox(child: Row(children: <Widget>[const Icon(Icons.inbox_rounded, color: C.dim), const SizedBox(width: 10), Text('السيارة فارغة. اطلب من المالك تحميل بضاعة.', style: tx(13.5, c: C.dim))])),
            for (final e in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassBox(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(e.key.name, style: tx(14.5, w: FontWeight.w600)),
                            if (e.key.company.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(e.key.company, style: tx(11.5, c: C.dim))),
                          ],
                        ),
                      ),
                      Text(qtyStr(e.value), style: tx(22, w: FontWeight.w700, c: e.value <= 3 ? C.warn : C.text)),
                      const SizedBox(width: 4),
                      Text(e.key.unit, style: tx(11.5, c: C.dim)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── السجل ─────────────────────────
class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final items = <_H>[
          ...st.sales.map((s) => _H(s.time, sale: s)),
          ...st.payments.map((p) => _H(p.time, pay: p)),
        ]..sort((a, b) => b.time.compareTo(a.time));
        final out = <Widget>[];
        String? lastDay;
        for (final h in items.take(150)) {
          final d = ymd(h.time);
          if (d != lastDay) {
            lastDay = d;
            out.add(Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text(d == ymd(DateTime.now()) ? 'اليوم' : dmy(h.time), style: tx(12.5, c: C.dim, w: FontWeight.w600))));
          }
          final shop = st.shopById(h.sale?.shopId ?? h.pay!.shopId);
          final isSale = h.sale != null;
          final amount = isSale ? h.sale!.total : h.pay!.amount;
          final pending = isSale ? h.sale!.pending : h.pay!.pending;
          out.add(Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pressable(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(sale: h.sale, pay: h.pay))),
              child: GlassBox(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: <Widget>[
                    Icon(isSale ? Icons.local_shipping_rounded : Icons.payments_rounded, color: isSale ? C.violetL : C.ok),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(shop?.name ?? '—', style: tx(14.5, w: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text('${hhmm(h.time)}  •  ${isSale ? h.sale!.receiptNo : h.pay!.receiptNo}', style: tx(11.5, c: C.dim)),
                        ],
                      ),
                    ),
                    if (pending) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.cloud_upload_outlined, size: 16, color: C.warn)),
                    Text('${money(amount)} ${st.currency}', style: tx(14.5, w: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: <Widget>[
            Text('سجل الوصولات', style: tx(21, w: FontWeight.w700)),
            if (out.isEmpty) Padding(padding: const EdgeInsets.only(top: 20), child: GlassBox(child: Text('لا عمليات بعد.', style: tx(13.5, c: C.dim)))),
            ...out,
          ],
        );
      },
    );
  }
}

class _H {
  final DateTime time;
  final SaleRec? sale;
  final PayRec? pay;
  _H(this.time, {this.sale, this.pay});
}
