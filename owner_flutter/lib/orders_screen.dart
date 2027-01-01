import 'package:flutter/material.dart';

import 'ctx.dart';
import 'dash.dart';
import 'haptics.dart';
import 'home.dart';
import 'launch.dart';
import 'omodels.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

class _Col {
  const _Col(this.key, this.title, this.color);
  final String key;
  final String title;
  final Color color;
}

const List<_Col> _cols = <_Col>[
  _Col('new', 'جديدة', C.lime),
  _Col('accepted', 'مقبولة · في الطريق', C.purple),
  _Col('delivered', 'سُلّمت', C.ok),
  _Col('rejected', 'مرفوضة', C.pink),
];

_Col _colOf(String status) {
  for (final c in _cols) {
    if (c.key == status) return c;
  }
  return _cols.first;
}

String _dayLabel(String day) {
  if (day.isEmpty) return '';
  final t = todayKey();
  if (day == t) return 'اليوم';
  if (day == addDays(t, 1)) return 'غدًا';
  final p = day.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}' : day;
}

String _qtyText(OOrderLine l) {
  final q = qtyStr(l.qty);
  if (l.perBox >= 2 && l.qty >= l.perBox && (l.qty % l.perBox) == 0) {
    return '$q ${l.unit.isEmpty ? 'قطعة' : l.unit} (${qtyStr(l.qty / l.perBox)} صندوق)';
  }
  return '$q ${l.unit.isEmpty ? 'قطعة' : l.unit}';
}

// ───────────────────────── لوحة الطلبات (Kanban) ─────────────────────────
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final PageController _pc = PageController(viewportFraction: 0.9);
  String _sel = 'new';
  String _query = '';

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _jump(String key) {
    final i = _cols.indexWhere((c) => c.key == key);
    if (i < 0) return;
    setState(() => _sel = key);
    if (_pc.hasClients) _pc.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final by = <String, List<OOrder>>{
          for (final c in _cols)
            c.key: st.orders.where((o) {
              if (o.status != c.key) return false;
              if (q.isEmpty) return true;
              return o.no.toLowerCase().contains(q) ||
                  o.shopName.toLowerCase().contains(q) ||
                  o.shopPhone.toLowerCase().contains(q) ||
                  o.lines.any((l) => l.name.toLowerCase().contains(q));
            }).toList(),
        };
        return ScreenFrame(
          st: st,
          title: 'الطلبات عن بُعد',
          actions: <Widget>[
            topIcon(Icons.refresh_rounded, () => st.sync(), tip: 'تحديث'),
          ],
          child: Column(
            children: <Widget>[
              if (st.ordersMissing)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: GlassBox(
                    tint: C.warn,
                    radius: 16,
                    padding: const EdgeInsets.all(12),
                    child: Text('الطلبات عن بُعد غير مفعّلة بعد. شغّل ملف migrate-009-orders.sql مرة واحدة في Supabase ثم حدّث.', style: tx(12.5, h: 1.5)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: tx(14),
                  decoration: InputDecoration(
                    hintText: 'ابحث برقم الطلب أو المحل أو المنتج',
                    hintStyle: tx(12.5, c: C.faint),
                    prefixIcon: const Icon(Icons.search_rounded, color: C.violetL),
                    suffixIcon: _query.isEmpty ? null : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _query = '')),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: FilterChips2(
                  items: <FChip>[for (final c in _cols) FChip(c.key, c.title.split(' ').first, count: by[c.key]!.length)],
                  selected: _sel,
                  onChanged: _jump,
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pc,
                  itemCount: _cols.length,
                  onPageChanged: (i) => setState(() => _sel = _cols[i].key),
                  itemBuilder: (context, i) => _ColumnView(col: _cols[i], orders: by[_cols[i].key]!, st: st),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}

class _ColumnView extends StatelessWidget {
  const _ColumnView({required this.col, required this.orders, required this.st});
  final _Col col;
  final List<OOrder> orders;
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final shown = orders.length > 40 ? orders.take(40).toList() : orders;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(26), border: Border.all(color: C.line)),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(width: 10, height: 10, decoration: BoxDecoration(color: col.color, shape: BoxShape.circle, boxShadow: <BoxShadow>[BoxShadow(color: col.color.withValues(alpha: 0.5), blurRadius: 8)])),
              const SizedBox(width: 8),
              Expanded(child: Text(col.title, style: tx(14.5, w: FontWeight.w700))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(color: col.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                child: Text('${orders.length}', style: tx(12, c: col.color, w: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text(col.key == 'new' ? 'لا طلبات جديدة الآن' : 'لا شيء هنا', style: tx(13, c: C.faint)))
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 14),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _OrderCard(o: shown[i], st: st),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.o, required this.st});
  final OOrder o;
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final w = o.workerId.isEmpty ? null : st.workerById(o.workerId);
    final name = o.shopName.isEmpty ? (st.shopById(o.shopId)?.name ?? 'محل') : o.shopName;
    return DCard(
      radius: 20,
      color: C.surface2,
      padding: const EdgeInsets.all(13),
      onTap: () => pushScreen(context, OrderScreen(id: o.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Avatar2(name, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w700)),
                    Text(o.no, textDirection: TextDirection.ltr, style: tx(11, c: C.dim)),
                  ],
                ),
              ),
              SizedBox(width: 96, child: DBig(money(o.total), unit: st.currency, size: 17)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              Tag('${o.itemCount} أصناف', icon: Icons.inventory_2_rounded, color: C.dim),
              if (o.shopPending) const Tag('محل جديد', icon: Icons.fiber_new_rounded, color: C.pink),
              if (o.savings > 0.5) Tag('وفّر ${money(o.savings)}', icon: Icons.local_offer_rounded, color: C.lime),
              if (o.lines.any((l) => l.free)) const Tag('فيه مجاني', icon: Icons.card_giftcard_rounded, color: C.orange),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              if (w != null) ...<Widget>[
                Avatar2(w.name, size: 22),
                const SizedBox(width: 6),
                Expanded(child: Text('${w.name} · ${_dayLabel(o.day)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim))),
              ] else
                const Spacer(),
              Text(agoOf(o.ts), style: tx(11, c: C.faint)),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── تفاصيل طلب ─────────────────────────
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.id});
  final String id;
  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  bool _busy = false;

  Future<void> _run(AppState st, Future<void> Function() f, String done) async {
    setState(() => _busy = true);
    try {
      await f();
      Hx.heartbeat();
      if (mounted) toast(context, done);
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(AppState st, OOrder o) async {
    final shop = st.shopById(o.shopId);
    var worker = (shop != null && shop.workerId.isNotEmpty && st.workerById(shop.workerId) != null) ? shop.workerId : (st.workers.isNotEmpty ? st.workers.first.id : '');
    var day = todayKey();
    final ok = await showSheet<bool>(context, (ctx) {
      return StatefulBuilder(builder: (ctx, setS) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('قبول الطلب وإسناده', textAlign: TextAlign.center, style: tx(18, w: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('سيظهر في خطة العامل كمهمة توصيل، ويختفي من هذه اللوحة عند تسليمه', textAlign: TextAlign.center, style: tx(12, c: C.dim, h: 1.5)),
            const SizedBox(height: 14),
            if (st.workers.isEmpty)
              Padding(padding: const EdgeInsets.all(12), child: Text('أضف عاملًا أولًا من شاشة العمال', textAlign: TextAlign.center, style: tx(13, c: C.warn)))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final w in st.workers)
                      Pressable(
                        scale: 0.98,
                        onTap: () => setS(() => worker = w.id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: worker == w.id ? C.lime.withValues(alpha: 0.10) : C.surface2,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: worker == w.id ? C.lime : C.line),
                          ),
                          child: Row(
                            children: <Widget>[
                              Avatar2(w.name, size: 34),
                              const SizedBox(width: 10),
                              Expanded(child: Text(w.name, style: tx(14.5, w: FontWeight.w600))),
                              if (shop != null && shop.workerId == w.id) const Tag('عامل هذا المحل', color: C.purple),
                              if (worker == w.id) const Padding(padding: EdgeInsetsDirectional.only(start: 8), child: Icon(Icons.check_circle_rounded, color: C.lime, size: 22)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                for (final d in <int>[0, 1, 2])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Pressable(
                        scale: 0.96,
                        onTap: () => setS(() => day = addDays(todayKey(), d)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: day == addDays(todayKey(), d) ? C.lime : C.surface2,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: day == addDays(todayKey(), d) ? C.lime : C.line),
                          ),
                          child: Text(d == 0 ? 'اليوم' : (d == 1 ? 'غدًا' : 'بعد غد'), style: tx(13.5, w: FontWeight.w600, c: day == addDays(todayKey(), d) ? C.onBrand : C.text)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            BigButton(icon: Icons.check_rounded, label: 'قبول وإسناد', onTap: worker.isEmpty ? null : () => Navigator.of(ctx).pop(true)),
          ],
        );
      });
    });
    if (ok != true || !mounted) return;
    await _run(st, () => st.acceptOrder(o, worker, day), 'تم القبول وأُضيف لخطة العامل');
  }

  Future<void> _reject(AppState st, OOrder o) async {
    final ctl = TextEditingController();
    final ok = await showSheet<bool>(context, (ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Icon(Icons.cancel_rounded, size: 42, color: C.bad),
          const SizedBox(height: 8),
          Text(o.status == 'accepted' ? 'إلغاء الطلب؟' : 'رفض الطلب؟', textAlign: TextAlign.center, style: tx(18, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(o.status == 'accepted' ? 'سيُحذف من خطة العامل.' : 'لن يُرسل شيء للمحل تلقائيًا؛ يمكنك الاتصال به.', textAlign: TextAlign.center, style: tx(12.5, c: C.dim)),
          const SizedBox(height: 14),
          Field(ctl: ctl, label: 'السبب (اختياري)', icon: Icons.notes_rounded),
          BigButton(icon: Icons.close_rounded, label: o.status == 'accepted' ? 'إلغاء الطلب' : 'رفض الطلب', danger: true, onTap: () => Navigator.of(ctx).pop(true)),
        ],
      );
    });
    final reason = ctl.text.trim();
    ctl.dispose();
    if (ok != true || !mounted) return;
    await _run(st, () => st.rejectOrder(o, reason), 'تم');
  }

  Future<void> _edit(AppState st, OOrder o) async {
    final req = o.raw['req'];
    final items = <String, double>{};
    final bundles = <String, int>{};
    if (req is Map) {
      if (req['items'] is List) {
        for (final e in req['items'] as List) {
          if (e is Map) items[toS(e['pid'])] = toD(e['qty']);
        }
      }
      if (req['bundles'] is List) {
        for (final e in req['bundles'] as List) {
          if (e is Map) bundles[toS(e['id'])] = toD(e['n']).round();
        }
      }
    }
    final ok = await showSheet<bool>(context, (ctx) {
      return StatefulBuilder(builder: (ctx, setS) {
        Widget stepper(String label, String sub, double q, void Function(double) set, double step, double step2) {
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w600)),
                      if (sub.isNotEmpty) Text(sub, style: tx(11, c: C.dim)),
                    ],
                  ),
                ),
                if (step2 > 1) _MiniBtn(icon: Icons.keyboard_double_arrow_down_rounded, onTap: () => set((q - step2) < 0 ? 0 : q - step2)),
                _MiniBtn(icon: Icons.remove_rounded, onTap: () => set((q - step) < 0 ? 0 : q - step)),
                SizedBox(width: 44, child: Center(child: Text(qtyStr(q), style: tx(15, w: FontWeight.w700, c: q == 0 ? C.bad : C.text)))),
                _MiniBtn(icon: Icons.add_rounded, onTap: () => set(q + step)),
                if (step2 > 1) _MiniBtn(icon: Icons.keyboard_double_arrow_up_rounded, onTap: () => set(q + step2)),
              ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('تعديل الكميات', textAlign: TextAlign.center, style: tx(18, w: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('الخادم يعيد التسعير بالعروض الحالية. الكمية 0 تحذف الصنف.', textAlign: TextAlign.center, style: tx(12, c: C.dim)),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final id in bundles.keys)
                    stepper(
                      'باقة: ${st.offerById(id)?.name ?? 'باقة'}',
                      'عدد الباقات',
                      bundles[id]!.toDouble(),
                      (v) => setS(() => bundles[id] = v.round()),
                      1,
                      1,
                    ),
                  for (final pid in items.keys)
                    stepper(
                      st.productById(pid)?.name ?? 'منتج',
                      (st.productById(pid)?.hasBox ?? false) ? 'الأزرار المزدوجة = صندوق (${qtyStr(st.productById(pid)!.perBox)})' : '',
                      items[pid]!,
                      (v) => setS(() => items[pid] = v),
                      1,
                      (st.productById(pid)?.hasBox ?? false) ? st.productById(pid)!.perBox : 1,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BigButton(icon: Icons.save_rounded, label: 'حفظ التعديل', onTap: () => Navigator.of(ctx).pop(true)),
          ],
        );
      });
    });
    if (ok != true || !mounted) return;
    final its = <Map<String, dynamic>>[
      for (final e in items.entries)
        if (e.value > 0) <String, dynamic>{'pid': e.key, 'qty': e.value},
    ];
    final bs = <Map<String, dynamic>>[
      for (final e in bundles.entries)
        if (e.value > 0) <String, dynamic>{'id': e.key, 'n': e.value},
    ];
    await _run(st, () => st.editOrder(o, its, bs), 'تم تعديل الطلب');
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final o = st.orderById(widget.id);
        if (o == null) {
          return ScreenFrame(st: st, title: 'الطلب', child: Center(child: Text('لم أجد هذا الطلب. حدّث الشاشة.', style: tx(14, c: C.dim))));
        }
        final shop = st.shopById(o.shopId);
        final col = _colOf(o.status);
        final name = o.shopName.isEmpty ? (shop?.name ?? 'محل') : o.shopName;
        final phone = o.shopPhone.isEmpty ? (shop?.phone ?? '') : o.shopPhone;
        final worker = o.workerId.isEmpty ? null : st.workerById(o.workerId);
        final listTotal = o.total + o.savings;
        return ScreenFrame(
          st: st,
          title: o.no,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              DCard(
                glow: o.isNew,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Avatar2(name, size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(name, style: tx(17, w: FontWeight.w700)),
                              if (o.shopOwner.isNotEmpty || phone.isNotEmpty)
                                Text('${o.shopOwner}${o.shopOwner.isNotEmpty && phone.isNotEmpty ? ' · ' : ''}$phone', textDirection: TextDirection.ltr, style: tx(12, c: C.dim)),
                            ],
                          ),
                        ),
                        StatusPill(color: col.color, text: col.key == 'accepted' ? 'مقبول' : col.title),
                      ],
                    ),
                    if (o.shopAddress.isNotEmpty) ...<Widget>[const SizedBox(height: 8), Text(o.shopAddress, style: tx(12.5, c: C.dim, h: 1.4))],
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        if (phone.isNotEmpty) Expanded(child: _ActBtn(icon: Icons.call_rounded, label: 'اتصال', onTap: () => callPhone(phone))),
                        if (phone.isNotEmpty) const SizedBox(width: 8),
                        if (waNumber(phone) != null) Expanded(child: _ActBtn(icon: Icons.chat_rounded, label: 'واتساب', onTap: () => openWhatsapp(phone, 'مرحبًا ${o.shopOwner.isEmpty ? '' : o.shopOwner}، بخصوص طلبكم ${o.no}'))),
                        if (waNumber(phone) != null) const SizedBox(width: 8),
                        if (shop != null && shop.hasLocation) Expanded(child: _ActBtn(icon: Icons.near_me_rounded, label: 'الموقع', onTap: () => openMapsAt(shop.lat, shop.lng))),
                      ],
                    ),
                  ],
                ),
              ),
              if (o.shopPending) ...<Widget>[
                const SizedBox(height: 10),
                GlassBox(
                  tint: C.pink,
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Text('محل جديد سجّل نفسه عبر QR العام (بموقعه التلقائي). قبول هذا الطلب يعتمده كعميل عندك.', style: tx(12.5, h: 1.5)),
                ),
              ],
              const SizedBox(height: 12),
              DCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SectionHead('البضاعة', sub: '${qtyStr(o.piecesTotal)} وحدة · ${o.lines.length} سطر'),
                    const SizedBox(height: 10),
                    for (final l in o.lines)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(l.name, style: tx(13.5, w: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(_qtyText(l), style: tx(11.5, c: C.dim)),
                                  if (l.free || l.bundleName.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 4),
                                    if (l.free) const Tag('مجاني', icon: Icons.card_giftcard_rounded, color: C.orange),
                                    if (!l.free && l.bundleName.isNotEmpty) Tag(l.bundleName, icon: Icons.inventory_rounded, color: C.purple),
                                  ],
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                Text(l.free ? '0' : money(l.total), style: tx(14, w: FontWeight.w700, c: l.free ? C.orange : C.text)),
                                if (!l.free && l.price < l.list - 0.005) Text(money(l.qty * l.list), style: tx(11, c: C.faint).copyWith(decoration: TextDecoration.lineThrough)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.only(top: 12, bottom: 6),
                      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.line))),
                      child: Column(
                        children: <Widget>[
                          if (o.savings > 0.5) ...<Widget>[
                            Row(children: <Widget>[Text('قيمة بلا عروض', style: tx(12.5, c: C.dim)), const Spacer(), Text(moneyOf(st, listTotal), style: tx(12.5, c: C.dim).copyWith(decoration: TextDecoration.lineThrough))]),
                            const SizedBox(height: 4),
                            Row(children: <Widget>[Text('وفّر المحل', style: tx(12.5, c: C.lime)), const Spacer(), Text(moneyOf(st, o.savings), style: tx(12.5, c: C.lime, w: FontWeight.w700))]),
                            const SizedBox(height: 8),
                          ],
                          Row(children: <Widget>[Text('الإجمالي', style: tx(15, w: FontWeight.w700)), const Spacer(), DBig(money(o.total), unit: st.currency, size: 22)]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (o.note.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                DCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[const DLabel('ملاحظة المحل'), const SizedBox(height: 6), Text(o.note, style: tx(13.5, h: 1.5))])),
              ],
              if (worker != null) ...<Widget>[
                const SizedBox(height: 12),
                DCard(
                  child: Row(
                    children: <Widget>[
                      Avatar2(worker.name, size: 38),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(worker.name, style: tx(14.5, w: FontWeight.w700)), Text('مُسند ${_dayLabel(o.day)}', style: tx(12, c: C.dim))])),
                    ],
                  ),
                ),
              ],
              if (o.status == 'rejected' && o.rejectReason.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                DCard(child: Text('سبب الرفض: ${o.rejectReason}', style: tx(13, c: C.dim, h: 1.5))),
              ],
              const SizedBox(height: 18),
              if (o.isNew) ...<Widget>[
                BigButton(icon: Icons.local_shipping_rounded, label: 'قبول وإسناد لعامل', busy: _busy, onTap: () => _accept(st, o)),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(child: _ActBtn(icon: Icons.tune_rounded, label: 'تعديل الكميات', onTap: _busy ? null : () => _edit(st, o))),
                    const SizedBox(width: 8),
                    Expanded(child: _ActBtn(icon: Icons.close_rounded, label: 'رفض', color: C.bad, onTap: _busy ? null : () => _reject(st, o))),
                  ],
                ),
              ] else if (o.status == 'accepted')
                _ActBtn(icon: Icons.close_rounded, label: 'إلغاء الطلب (يُحذف من خطة العامل)', color: C.bad, onTap: _busy ? null : () => _reject(st, o)),
            ],
          ),
        );
      },
    );
  }
}

class _ActBtn extends StatelessWidget {
  const _ActBtn({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    return Pressable(
      scale: 0.96,
      onTap: onTap == null
          ? null
          : () {
              Hx.tap();
              onTap!();
            },
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withValues(alpha: 0.30))),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: c),
              const SizedBox(width: 6),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(13, c: c, w: FontWeight.w600))),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  const _MiniBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.85,
      onTap: () {
        Hx.tap();
        onTap();
      },
      child: Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 18, color: C.text),
      ),
    );
  }
}
