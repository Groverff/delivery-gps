import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'models.dart';
import 'offers.dart';
import 'photo.dart';
import 'receipt_screen.dart';
import 'sfx.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

void _finishTask(AppState st, String shopId) {
  for (final t in st.tasks) {
    if (toS(t['shopId']) == shopId && (t['status'] ?? 'todo') == 'todo') {
      st.setTaskStatus(toS(t['id']), 'done');
      break;
    }
  }
}

Future<double?> _askNumber(BuildContext context, String title, double initial) {
  final ctl = TextEditingController(text: initial == initial.truncateToDouble() ? initial.toInt().toString() : initial.toString());
  return showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.surface2,
      title: Text(title, style: tx(16, w: FontWeight.w600)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: tx(20, w: FontWeight.w700),
        textAlign: TextAlign.center,
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('إلغاء', style: tx(14, c: C.dim))),
        TextButton(onPressed: () => Navigator.pop(ctx, parseNum(ctl.text)), child: Text('تم', style: tx(14, c: C.glow, w: FontWeight.w600))),
      ],
    ),
  );
}

// ───────────────────────── البيع ─────────────────────────
class SellScreen extends StatefulWidget {
  const SellScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<SellScreen> createState() => _SellScreenState();
}

String _badgeText(String b) => b == 'new' ? 'جديد' : (b == 'hot' ? 'الأكثر مبيعًا' : (b == 'limited' ? 'كمية محدودة' : ''));
Color _badgeColor(String b) => b == 'new' ? C.glow : (b == 'hot' ? C.warn : C.pink);

class _SellScreenState extends State<SellScreen> {
  final Map<String, double> _qty = <String, double>{};
  final Map<String, double> _price = <String, double>{}; // أسعار عدّلها العامل بيده فقط
  final Map<String, int> _bundles = <String, int>{};
  final Set<String> _box = <String>{}; // منتجات تُباع الآن بالصندوق (الزر +/− يضيف صندوقًا كاملًا)
  final TextEditingController _paid = TextEditingController();
  bool _paidTouched = false;
  bool _grid = false; // وضع العرض: شبكة صور كبيرة لإغراء المشتري
  String _q = '';
  bool _busy = false;
  String _orderId = ''; // طلب عن بُعد محمَّل في هذا البيع
  String _orderTaskId = '';
  String _vKind = ''; // قسيمة المحل المرفقة بالطلب: pct | gift
  double _vValue = 0;
  String _vLabel = '';
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {}); // يحدّث العدّ التنازلي وانتهاء العروض
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _paid.dispose();
    super.dispose();
  }

  Quote _quote(AppState st) => priceCart(
        products: st.products,
        listPrice: (p) => st.priceFor(widget.shop, p),
        items: _qty,
        bundles: _bundles,
        offers: st.offers,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        manual: _price,
        voucherPct: _vKind == 'pct' ? _vValue : null,
      );

  double _totalOf(Quote q) {
    var t = 0.0;
    for (final l in q.lines) {
      t += l.total;
    }
    return (t * 100).roundToDouble() / 100;
  }

  double _paidValue(double total) => _paidTouched ? parseNum(_paid.text) : total;

  bool _fitsPid(AppState st, String pid) => (_quote(st).need()[pid] ?? 0) <= st.vanQty(pid) + 1e-9;

  bool _allFit(AppState st) {
    for (final e in _quote(st).need().entries) {
      if (e.value > st.vanQty(e.key) + 1e-9) return false;
    }
    return true;
  }

  void _change(AppState st, Product p, double d) {
    final cur = _qty[p.id] ?? 0;
    var next = cur + d;
    if (next < 0) next = 0;
    _qty[p.id] = next;
    if (d > 0 && !_fitsPid(st, p.id)) {
      var n = next;
      while (n > cur) {
        n -= 1;
        _qty[p.id] = n;
        if (_fitsPid(st, p.id)) break;
      }
      if (n < cur) n = cur;
      next = n;
      _qty[p.id] = n;
      Hx.warn();
      final max = st.vanQty(p.id);
      toast(context, 'المتوفر في السيارة: ${qtyStr(max < 0 ? 0 : max)} (يشمل المجاني والباقات)', bad: true);
    } else {
      Hx.tap();
      if (d > 0) flyDot(context);
    }
    setState(() => _qty[p.id] = next);
  }

  void _setBundle(AppState st, String id, int n) {
    final old = _bundles[id] ?? 0;
    if (n <= 0) {
      _bundles.remove(id);
    } else {
      _bundles[id] = n;
    }
    if (n > old && !_allFit(st)) {
      if (old <= 0) {
        _bundles.remove(id);
      } else {
        _bundles[id] = old;
      }
      Hx.warn();
      toast(context, 'لا يكفي ما في السيارة لهذه الباقة', bad: true);
      return;
    }
    Hx.tap();
    setState(() {});
  }

  Product? _prod(AppState st, String pid) {
    for (final p in st.products) {
      if (p.id == pid) return p;
    }
    return null;
  }

  // ───── طلب عن بُعد معيّن لهذا المحل ─────
  Map<String, dynamic>? _orderTask(AppState st) {
    for (final t in st.tasks) {
      if (toS(t['shopId']) == widget.shop.id && toS(t['orderId']).isNotEmpty && (t['status'] ?? 'todo') == 'todo') return t;
    }
    return null;
  }

  void _loadOrder(AppState st, Map<String, dynamic> t) {
    final short = <String>[];
    _qty.clear();
    _bundles.clear();
    final req = t['req'];
    if (req is Map) {
      final its = req['items'];
      if (its is List) {
        for (final e in its) {
          if (e is! Map) continue;
          final p = _prod(st, toS(e['pid']));
          final want = toD(e['qty']);
          if (p == null || want <= 0) continue;
          _qty[p.id] = want;
          while ((_qty[p.id] ?? 0) > 0 && !_fitsPid(st, p.id)) {
            _qty[p.id] = (_qty[p.id] ?? 0) - 1;
          }
          if ((_qty[p.id] ?? 0) < want) short.add(p.name);
        }
      }
      final bs = req['bundles'];
      if (bs is List) {
        for (final e in bs) {
          if (e is! Map) continue;
          final id = toS(e['id']);
          final n = toD(e['n']).round();
          if (n <= 0) continue;
          _bundles[id] = n;
          if (!_allFit(st) || !st.liveOffers.any((o) => o.id == id)) {
            _bundles.remove(id);
            short.add('باقة');
          }
        }
      }
    }
    _orderId = toS(t['orderId']);
    _orderTaskId = toS(t['id']);
    _vKind = '';
    _vValue = 0;
    _vLabel = '';
    if (req is Map && req['voucher'] is Map) {
      final v = req['voucher'] as Map;
      final k = toS(v['kind']);
      if (k == 'pct' || k == 'gift') {
        _vKind = k;
        _vValue = toD(v['value']);
        _vLabel = toS(v['label']);
      }
    }
    Hx.light();
    setState(() {});
    if (short.isNotEmpty) toast(context, 'ينقص في السيارة: ${short.join('، ')}', bad: true);
  }

  // ───── كرّر آخر طلب لهذا المحل ─────
  SaleRec? _lastSale(AppState st) {
    for (final s in st.sales) {
      if (s.shopId == widget.shop.id && s.lines.any((l) => l.price > 0)) return s;
    }
    return null;
  }

  void _repeatLast(AppState st, SaleRec s) {
    _qty.clear();
    _bundles.clear();
    var skipped = 0;
    for (final l in s.lines) {
      if (l.price <= 0) continue; // المجاني يُحسب من العروض الحالية
      final p = _prod(st, l.pid);
      if (p == null) {
        skipped++;
        continue;
      }
      _qty[p.id] = (_qty[p.id] ?? 0) + l.qty;
    }
    for (final pid in _qty.keys.toList()) {
      final want = _qty[pid] ?? 0;
      while ((_qty[pid] ?? 0) > 0 && !_fitsPid(st, pid)) {
        _qty[pid] = (_qty[pid] ?? 0) - 1;
      }
      if ((_qty[pid] ?? 0) < want) skipped++;
    }
    _qty.removeWhere((k, v) => v <= 0);
    _orderId = '';
    _orderTaskId = '';
    _vKind = '';
    _vValue = 0;
    _vLabel = '';
    Hx.light();
    setState(() {});
    toast(context, skipped == 0 ? 'تمت إعادة آخر طلب' : 'أُعيد الطلب، وتعذّر $skipped صنف (غير متوفر في السيارة)', bad: skipped > 0);
  }

  Future<void> _confirm(AppState st) async {
    final qt = _quote(st);
    if (qt.lines.isEmpty) return;
    for (final e in qt.need().entries) {
      if (e.value > st.vanQty(e.key) + 1e-9) {
        toast(context, 'ما في السيارة لا يكفي لهذا الطلب', bad: true);
        return;
      }
    }
    final lines = <Line>[for (final l in qt.lines) Line(pid: l.pid, name: l.name, company: l.company, unit: l.unit, qty: l.qty, price: l.price)];
    final total = _totalOf(qt);
    var paid = _paidValue(total);
    if (paid < 0) paid = 0;
    if (paid > total) paid = total;
    setState(() => _busy = true);
    final sale = st.addSale(widget.shop, lines, paid, orderId: _orderId);
    if (_orderTaskId.isNotEmpty) {
      st.setTaskStatus(_orderTaskId, 'done');
    } else {
      _finishTask(st, widget.shop.id);
    }
    Hx.heartbeat(quiet: true);
    Sfx.cash();
    Sfx.later(const Duration(milliseconds: 700), Sfx.horn);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(sale: sale, fresh: true)));
  }

  String _offerText(AppState st, Offer o) {
    final p = _prod(st, o.pid);
    final pn = p?.name ?? 'منتج';
    if (o.kind == 'free') return 'اشترِ ${qtyStr(o.buy)} من $pn واحصل على ${qtyStr(o.free)} مجانًا';
    if (o.kind == 'tier') return '$pn: من ${qtyStr(o.minQty)} وحدة بسعر ${money(o.price)} ${st.currency}';
    return o.name.isEmpty ? 'باقة' : o.name;
  }

  String _left(Offer o) {
    if (o.to == 0) return '';
    final ms = o.to - DateTime.now().millisecondsSinceEpoch;
    if (ms <= 0 || ms > 7 * 86400000) return '';
    final m = ms ~/ 60000;
    if (m < 60) return 'ينتهي خلال $m د';
    final h = m ~/ 60;
    if (h < 48) return 'ينتهي خلال $hس ${m % 60}د';
    return 'ينتهي خلال ${h ~/ 24} أيام';
  }

  void _useOffer(AppState st, Offer o) {
    if (o.kind == 'bundle') {
      _setBundle(st, o.id, (_bundles[o.id] ?? 0) + 1);
      return;
    }
    final p = _prod(st, o.pid);
    if (p == null) {
      toast(context, 'هذا المنتج غير موجود في سيارتك', bad: true);
      return;
    }
    final cur = _qty[p.id] ?? 0;
    final target = o.kind == 'free' ? o.buy : o.minQty;
    if (cur >= target) {
      toast(context, 'العرض مطبّق على الكمية الحالية');
      return;
    }
    _change(st, p, target - cur);
  }

  Widget _offerStrip(AppState st) {
    final live = st.liveOffers;
    if (live.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        height: 128,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: live.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final o = live[i];
            final left = _left(o);
            final color = o.kind == 'free' ? C.warn : (o.kind == 'tier' ? C.glow : C.violetL);
            final icon = o.kind == 'free' ? Icons.card_giftcard_rounded : (o.kind == 'tier' ? Icons.trending_down_rounded : Icons.inventory_rounded);
            return Container(
              width: 236,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: <Color>[color.withValues(alpha: 0.20), C.surface2]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(children: <Widget>[
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 6),
                    Text(o.kind == 'free' ? 'كمية مجانية' : (o.kind == 'tier' ? 'سعر الكمية' : 'باقة'), style: tx(11.5, c: color, w: FontWeight.w700)),
                    const Spacer(),
                    if (left.isNotEmpty) Text(left, style: tx(10.5, c: C.warn, w: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 6),
                  Expanded(child: Text(_offerText(st, o), maxLines: 3, overflow: TextOverflow.ellipsis, style: tx(13, w: FontWeight.w600, h: 1.4))),
                  Row(children: <Widget>[
                    if (o.kind == 'bundle') Text('${money(o.price)} ${st.currency}', style: tx(14, w: FontWeight.w800, c: C.glow)),
                    const Spacer(),
                    Pressable(
                      onTap: () => _useOffer(st, o),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(14), border: Border.all(color: color)),
                        child: Text(o.kind == 'bundle' ? 'أضف الباقة' : 'طبّق', style: tx(12, w: FontWeight.w700)),
                      ),
                    ),
                  ]),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bundlesInCart(AppState st) {
    if (_bundles.isEmpty) return const SizedBox.shrink();
    return Column(
      children: <Widget>[
        for (final e in _bundles.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassBox(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              radius: 18,
              tint: C.violet,
              child: Row(
                children: <Widget>[
                  const Icon(Icons.inventory_rounded, color: C.glow, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(builder: (context) {
                      Offer? o;
                      for (final x in st.offers) {
                        if (x.id == e.key) o = x;
                      }
                      return Text(o == null ? 'باقة' : (o.name.isEmpty ? 'باقة' : o.name), style: tx(14, w: FontWeight.w700));
                    }),
                  ),
                  Pressable(onTap: () => _setBundle(st, e.key, e.value - 1), child: _round(Icons.remove_rounded, true)),
                  SizedBox(width: 36, child: Text('${e.value}', textAlign: TextAlign.center, style: tx(19, w: FontWeight.w800, c: C.glow))),
                  Pressable(onTap: () => _setBundle(st, e.key, e.value + 1), child: _round(Icons.add_rounded, true)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _banners(AppState st) {
    final t = _orderTask(st);
    final last = _lastSale(st);
    final cartEmpty = _qty.values.every((v) => v <= 0) && _bundles.isEmpty;
    final out = <Widget>[];
    if (t != null && _orderId.isEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GlassBox(
          tint: C.glow,
          radius: 18,
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(children: <Widget>[
            const Icon(Icons.shopping_basket_rounded, color: C.glow),
            const SizedBox(width: 10),
            Expanded(child: Text('طلب ${toS(t['orderNo'])} من هذا المحل بانتظار التسليم', style: tx(13, w: FontWeight.w600, h: 1.4))),
            Pressable(
              onTap: () => _loadOrder(st, t),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(gradient: C.brand, borderRadius: BorderRadius.circular(14)), child: Text('حمّل الطلب', style: tx(12.5, w: FontWeight.w700, c: C.onBrand))),
            ),
          ]),
        ),
      ));
    }
    if (_orderId.isNotEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
          Tag('تسليم طلب عن بُعد — يُغلق الطلب تلقائيًا', color: C.ok, icon: Icons.verified_rounded),
          if (_vKind == 'pct' && _vValue > 0) Tag('قسيمة المحل −${qtyStr(_vValue > 50 ? 50 : _vValue)}%${_vLabel.isEmpty ? '' : ' · $_vLabel'}', color: C.warn, icon: Icons.confirmation_number_rounded),
          if (_vKind == 'gift') Tag('سلّم الهدية: ${_vLabel.isEmpty ? 'مكافأة المحل' : _vLabel}', color: C.warn, icon: Icons.card_giftcard_rounded),
        ]),
      ));
    }
    if (last != null && cartEmpty && _orderId.isEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Pressable(
          onTap: () => _repeatLast(st, last),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
            child: Row(children: <Widget>[
              const Icon(Icons.replay_rounded, color: C.glow, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('كرّر آخر طلب (${last.lines.where((l) => l.price > 0).length} صنف · ${money(last.total)} ${st.currency})', style: tx(13, w: FontWeight.w600))),
            ]),
          ),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: widget.shop.name,
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final q = _q.trim();
          final all = st.products.where((p) => q.isEmpty || p.name.contains(q) || p.company.contains(q)).toList();
          final avail = all.where((p) => st.vanQty(p.id) > 0).toList();
          avail.sort((a, b) => a.company.compareTo(b.company));
          final none = all.where((p) => st.vanQty(p.id) <= 0).toList();
          final quote = _quote(st);
          final total = _totalOf(quote);
          final paid = _paidValue(total);
          final remain = total - paid;
          final count = <String>{for (final l in quote.lines) l.pid}.length;
          final children = <Widget>[];
          if (q.isEmpty) {
            children.add(_banners(st));
            children.add(_offerStrip(st));
            children.add(_bundlesInCart(st));
          }
          if (_grid) {
            final cw = (MediaQuery.of(context).size.width - 32 - 10) / 2;
            children.add(GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: (cw - 20) + 236),
              children: <Widget>[for (final p in avail) _card(st, p, quote)],
            ));
          } else {
            String? lastCo;
            for (final p in avail) {
              if (p.company != lastCo) {
                lastCo = p.company;
                children.add(Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 6),
                  child: Row(children: <Widget>[const Icon(Icons.business_rounded, size: 15, color: C.glow), const SizedBox(width: 6), Text(p.company.isEmpty ? 'بدون شركة' : p.company, style: tx(12.5, c: C.glow, w: FontWeight.w600))]),
                ));
              }
              children.add(_row(st, p, quote));
            }
          }
          if (none.isNotEmpty) {
            children.add(Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text('غير متوفرة في السيارة', style: tx(12, c: C.faint))));
            for (final p in none.take(12)) {
              children.add(Opacity(
                opacity: 0.45,
                child: Padding(padding: const EdgeInsets.only(bottom: 6), child: GlassBox(padding: const EdgeInsets.all(12), child: Text(p.name, style: tx(13.5)))),
              ));
            }
          }
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _q = v),
                        style: tx(14),
                        decoration: InputDecoration(hintText: 'ابحث عن صنف…', hintStyle: tx(13.5, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pressable(
                      onTap: () {
                        Hx.tap();
                        setState(() => _grid = !_grid);
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: _grid ? C.violet.withValues(alpha: 0.28) : C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: _grid ? C.violetL : C.line)),
                        child: Icon(_grid ? Icons.view_agenda_rounded : Icons.grid_view_rounded, color: _grid ? C.glow : C.dim, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), children: children)),
              Container(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
                decoration: BoxDecoration(color: C.surface, border: const Border(top: BorderSide(color: C.line)), borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text('$count صنف', style: tx(12.5, c: C.dim)),
                        if (quote.savings > 0.5) ...<Widget>[const SizedBox(width: 8), Tag('وفّر ${money(quote.savings)} ${st.currency}', color: C.ok, icon: Icons.local_offer_rounded)],
                        const Spacer(),
                        Text('${money(total)} ${st.currency}', style: tx(22, w: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: TextField(
                              controller: _paid,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              onChanged: (_) => setState(() => _paidTouched = true),
                              style: tx(15, w: FontWeight.w600),
                              decoration: InputDecoration(
                                hintText: 'المدفوع: ${money(total)}',
                                hintStyle: tx(13.5, c: C.faint),
                                prefixIcon: const Icon(Icons.payments_rounded, color: C.ok, size: 20),
                                isDense: true,
                              ),
                              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫]'))],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _chip('كامل', () => setState(() {
                              _paidTouched = false;
                              _paid.clear();
                            })),
                        const SizedBox(width: 6),
                        _chip('نصف', () => setState(() {
                              _paidTouched = true;
                              _paid.text = (total / 2).roundToDouble().toInt().toString();
                            })),
                        const SizedBox(width: 6),
                        _chip('دين', () => setState(() {
                              _paidTouched = true;
                              _paid.text = '0';
                            })),
                      ],
                    ),
                    if (remain > 0.5) Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: AlignmentDirectional.centerStart, child: Tag('يبقى عليه ${money(remain)} ${st.currency}', color: C.warn))),
                    const SizedBox(height: 10),
                    BigButton(icon: Icons.check_circle_rounded, label: 'تأكيد التسليم', busy: _busy, onTap: count == 0 ? null : () => _confirm(st)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, VoidCallback onTap) {
    return Pressable(
      onTap: () {
        Hx.tap();
        onTap();
      },
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
        child: Text(label, style: tx(12.5, w: FontWeight.w600)),
      ),
    );
  }

  /// معلومات سعر المنتج في السلة الحالية: السعر الفعلي، سعر القائمة، والمجاني
  ({double price, double list, double free}) _info(AppState st, Product p, Quote qt) {
    var price = _price[p.id] ?? st.priceFor(widget.shop, p);
    final list = st.priceFor(widget.shop, p);
    var free = 0.0;
    for (final l in qt.lines) {
      if (l.pid != p.id || l.bundleId.isNotEmpty) continue;
      if (l.free) {
        free += l.qty;
      } else {
        price = l.price;
      }
    }
    return (price: price, list: list, free: free);
  }

  /// سطر وصف عروض منتج (تلميح يشجّع على زيادة الكمية)
  String _hint(AppState st, Product p) {
    for (final o in st.liveOffers) {
      if (o.pid != p.id) continue;
      if (o.kind == 'free') return 'اشترِ ${qtyStr(o.buy)} + ${qtyStr(o.free)} مجانًا';
      if (o.kind == 'tier') return 'من ${qtyStr(o.minQty)}: ${money(o.price)} ${st.currency}';
    }
    return '';
  }

  Widget _badges(AppState st, Product p) {
    final b = p.badge.isNotEmpty ? p.badge : (st.best.contains(p.id) ? 'hot' : '');
    if (b.isEmpty) return const SizedBox.shrink();
    return Tag(_badgeText(b), color: _badgeColor(b), icon: b == 'new' ? Icons.fiber_new_rounded : (b == 'hot' ? Icons.local_fire_department_rounded : Icons.hourglass_bottom_rounded));
  }

  // ───── بطاقة العرض (وضع الشبكة) ─────
  Widget _card(AppState st, Product p, Quote qt) {
    final q = _qty[p.id] ?? 0;
    final stock = st.vanQty(p.id);
    final inf = _info(st, p, qt);
    final nb = st.boxOf(p);
    final boxMode = nb >= 2 && _box.contains(p.id);
    final step = boxMode ? nb : 1.0;
    final shown = boxMode ? (q / nb).floorToDouble() : q;
    final hint = _hint(st, p);
    final w = (MediaQuery.of(context).size.width - 32 - 10) / 2;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: q > 0 ? C.violetL : C.line, width: q > 0 ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Stack(
            children: <Widget>[
              PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: w - 20, radius: 18, viewer: true, title: p.name, shareText: '${p.name}${p.company.isEmpty ? '' : ' - ${p.company}'}'),
              PositionedDirectional(top: 6, start: 6, child: _badges(st, p)),
            ],
          ),
          const SizedBox(height: 8),
          Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w700, h: 1.3)),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text('${money(inf.price)} ${st.currency}', style: tx(14, w: FontWeight.w800, c: inf.price < inf.list - 0.005 ? C.ok : C.glow)),
              if (inf.price < inf.list - 0.005) ...<Widget>[const SizedBox(width: 6), Text(money(inf.list), style: tx(11, c: C.faint).copyWith(decoration: TextDecoration.lineThrough))],
            ],
          ),
          if (hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.warn, w: FontWeight.w600))),
          if (inf.free > 0) Padding(padding: const EdgeInsets.only(top: 2), child: Text('+ ${qtyStr(inf.free)} مجانًا', style: tx(11, c: C.ok, w: FontWeight.w700))),
          const Spacer(),
          Row(
            children: <Widget>[
              Pressable(onTap: q > 0 ? () => _change(st, p, -step) : null, child: _round(Icons.remove_rounded, q > 0)),
              Expanded(child: RollText(qtyStr(shown), style: tx(19, w: FontWeight.w800, c: q > 0 ? C.glow : C.faint))),
              Pressable(onTap: () => _change(st, p, step), onLongPress: () => _change(st, p, step * 5), child: _round(Icons.add_rounded, true)),
            ],
          ),
          if (nb >= 2)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: <Widget>[
                _seg('قطعة', !boxMode, () => setState(() => _box.remove(p.id))),
                const SizedBox(width: 6),
                _seg('صندوق ×${qtyStr(nb)}', boxMode, () => setState(() => _box.add(p.id))),
              ]),
            ),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('متوفر ${qtyStr(stock)}', style: tx(10.5, c: C.dim))),
        ],
      ),
    );
  }

  Widget _row(AppState st, Product p, Quote qt) {
    final q = _qty[p.id] ?? 0;
    final stock = st.vanQty(p.id);
    final inf = _info(st, p, qt);
    final unit = inf.price;
    final edited = _price.containsKey(p.id);
    final nb = st.boxOf(p); // عدد القطع في الصندوق (0 = غير معروف بعد)
    final boxMode = nb >= 2 && _box.contains(p.id);
    final step = boxMode ? nb : 1.0;
    final shown = boxMode ? (q / nb).floorToDouble() : q;
    final hint = _hint(st, p);
    final badge = _badges(st, p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassBox(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        radius: 20,
        tint: q > 0 ? C.violet : null,
        child: Row(
          children: <Widget>[
            PhotoThumb(
              path: p.photo,
              icon: Icons.inventory_2_rounded,
              color: C.violetL,
              size: 52,
              radius: 16,
              viewer: true,
              title: p.name,
              shareText: '${p.name}${p.company.isEmpty ? '' : ' - ${p.company}'}',
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(p.name, style: tx(14.5, w: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Pressable(
                        onTap: st.priceEditable
                            ? () async {
                                final v = await _askNumber(context, 'سعر ${p.name}', unit);
                                if (v != null && v >= 0) setState(() => _price[p.id] = v);
                              }
                            : null,
                        child: Tag('${money(unit)} ${st.currency}', color: edited ? C.warn : (unit < inf.list - 0.005 ? C.ok : C.violetL), icon: st.priceEditable ? Icons.edit_rounded : null),
                      ),
                      Text('متوفر ${qtyStr(stock)}${nb >= 2 && boxText(stock, nb).isNotEmpty ? ' (${boxText(stock, nb)})' : ''}', style: tx(11, c: C.dim)),
                      badge,
                    ],
                  ),
                  if (hint.isNotEmpty || inf.free > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(inf.free > 0 ? '+ ${qtyStr(inf.free)} مجانًا' : hint, style: tx(11, c: inf.free > 0 ? C.ok : C.warn, w: FontWeight.w600)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        _seg('قطعة', !boxMode, () => setState(() => _box.remove(p.id))),
                        _seg(nb >= 2 ? 'صندوق ×${qtyStr(nb)}' : 'صندوق', boxMode, () async {
                          if (nb < 2) {
                            final ok = await _askBox(st, p);
                            if (!ok) return;
                          }
                          setState(() => _box.add(p.id));
                        }),
                        // عدد القطع كتبه العامل بنفسه (لم يحدّده المالك): يمكنه تعديله
                        if (nb >= 2 && !p.hasBox) Pressable(onTap: () => _askBox(st, p), child: const Icon(Icons.edit_rounded, size: 16, color: C.dim)),
                        if (q > 0 && nb >= 2) Text(boxMode ? '= ${qtyStr(q)} قطعة' : (boxText(q, nb).isEmpty ? '' : '= ${boxText(q, nb)}'), style: tx(11, c: C.glow, w: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Pressable(onTap: q > 0 ? () => _change(st, p, -step) : null, child: _round(Icons.remove_rounded, q > 0)),
            SizedBox(
              width: 44,
              child: RollText(qtyStr(shown), style: tx(20, w: FontWeight.w800, c: q > 0 ? C.glow : C.faint)),
            ),
            Pressable(onTap: () => _change(st, p, step), onLongPress: () => _change(st, p, step * 5), child: _round(Icons.add_rounded, true)),
          ],
        ),
      ),
    );
  }

  /// يسأل: كم قطعة في صندوق هذا المنتج؟ ويحفظها على هذا الجهاز. true إن أُدخل رقم صالح.
  Future<bool> _askBox(AppState st, Product p) async {
    final cur = st.boxOf(p);
    final v = await _askNumber(context, 'كم قطعة في صندوق ${p.name}؟', cur >= 2 ? cur : 12);
    if (v == null) return false;
    if (v < 2) {
      if (mounted) toast(context, 'اكتب عدد القطع في الصندوق (2 أو أكثر)', bad: true);
      return false;
    }
    await st.setBoxOf(p.id, v.roundToDouble());
    if (mounted) setState(() {});
    return true;
  }

  /// زر صغير لاختيار وحدة البيع (قطعة / صندوق)
  Widget _seg(String label, bool on, VoidCallback onTap) {
    return Pressable(
      onTap: () {
        Hx.tap();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: on ? C.violet.withValues(alpha: 0.28) : C.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? C.violetL : C.line),
        ),
        child: Text(label, style: tx(11.5, c: on ? C.text : C.dim, w: on ? FontWeight.w700 : FontWeight.w400)),
      ),
    );
  }

  Widget _round(IconData icon, bool on) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: on ? C.violet.withValues(alpha: 0.25) : C.surface2, shape: BoxShape.circle, border: Border.all(color: C.line)),
      child: Icon(icon, color: on ? C.glow : C.faint, size: 22),
    );
  }
}

// ───────────────────────── التحصيل ─────────────────────────
class CollectScreen extends StatefulWidget {
  const CollectScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<CollectScreen> createState() => _CollectScreenState();
}

class _CollectScreenState extends State<CollectScreen> {
  final TextEditingController _amt = TextEditingController();

  @override
  void dispose() {
    _amt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final bal = st.balanceOf(widget.shop.id);
    return ScreenFrame(
      st: st,
      title: 'تحصيل — ${widget.shop.name}',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: <Widget>[
          GlassBox(
            tint: bal > 0 ? C.warn : C.ok,
            child: Row(
              children: <Widget>[
                Icon(Icons.account_balance_wallet_rounded, color: bal > 0 ? C.warn : C.ok, size: 28),
                const SizedBox(width: 12),
                Expanded(child: Text(bal > 0 ? 'عليه' : 'لا دين عليه', style: tx(14, c: C.dim))),
                Text('${money(bal > 0 ? bal : 0)} ${st.currency}', style: tx(22, w: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amt,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            style: tx(30, w: FontWeight.w800),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: 'المبلغ المستلَم', hintStyle: tx(16, c: C.faint)),
          ),
          const SizedBox(height: 10),
          if (bal > 0)
            Row(
              children: <Widget>[
                Expanded(
                  child: Pressable(
                    onTap: () => setState(() => _amt.text = bal.round().toString()),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                      child: Text('كامل الدين', style: tx(13, w: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Pressable(
                    onTap: () => setState(() => _amt.text = (bal / 2).round().toString()),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                      child: Text('نصفه', style: tx(13, w: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 22),
          BigButton(
            icon: Icons.check_circle_rounded,
            label: 'تأكيد الاستلام',
            onTap: parseNum(_amt.text) > 0
                ? () {
                    final p = st.addPayment(widget.shop, parseNum(_amt.text));
                    Hx.heartbeat();
                    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(pay: p, fresh: true)));
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
