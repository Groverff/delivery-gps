import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'models.dart';
import 'photo.dart';
import 'receipt_screen.dart';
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

class _SellScreenState extends State<SellScreen> {
  final Map<String, double> _qty = <String, double>{};
  final Map<String, double> _price = <String, double>{};
  final Set<String> _box = <String>{}; // منتجات تُباع الآن بالصندوق (الزر +/− يضيف صندوقًا كاملًا)
  final TextEditingController _paid = TextEditingController();
  bool _paidTouched = false;
  String _q = '';
  bool _busy = false;

  @override
  void dispose() {
    _paid.dispose();
    super.dispose();
  }

  double _unit(AppState st, Product p) => _price[p.id] ?? st.priceFor(widget.shop, p);

  double _total(AppState st) {
    var t = 0.0;
    for (final p in st.products) {
      final q = _qty[p.id] ?? 0;
      if (q > 0) t += q * _unit(st, p);
    }
    return (t * 100).roundToDouble() / 100;
  }

  double _paidValue(double total) => _paidTouched ? parseNum(_paid.text) : total;

  void _change(AppState st, Product p, double d) {
    final cur = _qty[p.id] ?? 0;
    final max = st.vanQty(p.id);
    var next = cur + d;
    if (next < 0) next = 0;
    if (next > max) {
      Hx.warn();
      toast(context, 'المتوفر في السيارة: ${qtyStr(max < 0 ? 0 : max)}', bad: true);
      next = max < 0 ? 0 : max;
    } else {
      Hx.tap();
    }
    setState(() => _qty[p.id] = next);
  }

  Future<void> _confirm(AppState st) async {
    final lines = <Line>[];
    for (final p in st.products) {
      final q = _qty[p.id] ?? 0;
      if (q > 0) lines.add(Line(pid: p.id, name: p.name, company: p.company, unit: p.unit, qty: q, price: _unit(st, p)));
    }
    if (lines.isEmpty) return;
    final total = _total(st);
    var paid = _paidValue(total);
    if (paid < 0) paid = 0;
    if (paid > total) paid = total;
    setState(() => _busy = true);
    final sale = st.addSale(widget.shop, lines, paid);
    _finishTask(st, widget.shop.id);
    Hx.heartbeat();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(sale: sale, fresh: true)));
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
          final total = _total(st);
          final paid = _paidValue(total);
          final remain = total - paid;
          final count = _qty.values.where((v) => v > 0).length;
          final children = <Widget>[];
          String? lastCo;
          for (final p in avail) {
            if (p.company != lastCo) {
              lastCo = p.company;
              children.add(Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Row(children: <Widget>[const Icon(Icons.business_rounded, size: 15, color: C.glow), const SizedBox(width: 6), Text(p.company.isEmpty ? 'بدون شركة' : p.company, style: tx(12.5, c: C.glow, w: FontWeight.w600))]),
              ));
            }
            children.add(_row(st, p));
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
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  style: tx(14),
                  decoration: InputDecoration(hintText: 'ابحث عن صنف…', hintStyle: tx(13.5, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim), isDense: true),
                ),
              ),
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), children: children)),
              Container(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
                decoration: BoxDecoration(color: C.surface, border: const Border(top: BorderSide(color: C.line)), borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text('$count صنف', style: tx(12.5, c: C.dim)),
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

  Widget _row(AppState st, Product p) {
    final q = _qty[p.id] ?? 0;
    final stock = st.vanQty(p.id);
    final unit = _unit(st, p);
    final edited = _price.containsKey(p.id);
    final nb = st.boxOf(p); // عدد القطع في الصندوق (0 = غير معروف بعد)
    final boxMode = nb >= 2 && _box.contains(p.id);
    final step = boxMode ? nb : 1.0;
    final shown = boxMode ? (q / nb).floorToDouble() : q;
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
                        child: Tag('${money(unit)} ${st.currency}', color: edited ? C.warn : C.violetL, icon: st.priceEditable ? Icons.edit_rounded : null),
                      ),
                      Text('متوفر ${qtyStr(stock)}${nb >= 2 && boxText(stock, nb).isNotEmpty ? ' (${boxText(stock, nb)})' : ''}', style: tx(11, c: C.dim)),
                    ],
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
              child: Text(qtyStr(shown), textAlign: TextAlign.center, style: tx(20, w: FontWeight.w800, c: q > 0 ? C.glow : C.faint)),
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
