import 'package:flutter/material.dart';

import 'ctx.dart';
import 'dash.dart';
import 'haptics.dart';
import 'home.dart';
import 'omodels.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

/// وصف مقروء للعرض
String offerTitle(AppState st, OOffer f) {
  final p = st.productById(f.pid);
  final pn = p?.name ?? 'منتج محذوف';
  if (f.kind == 'free') return 'اشترِ ${qtyStr(f.buy)} من $pn واحصل على ${qtyStr(f.free)} مجانًا';
  if (f.kind == 'tier') return '$pn: من ${qtyStr(f.minQty)} وحدة بسعر ${money(f.price)} ${st.currency} للوحدة';
  return f.name.isEmpty ? 'باقة' : f.name;
}

String _kindName(String k) => k == 'free' ? 'كمية مجانية' : (k == 'tier' ? 'سعر الكمية' : 'باقة جاهزة');
IconData _kindIcon(String k) => k == 'free' ? Icons.card_giftcard_rounded : (k == 'tier' ? Icons.trending_down_rounded : Icons.inventory_rounded);
Color _kindColor(String k) => k == 'free' ? C.orange : (k == 'tier' ? C.lime : C.purple);

String _dateOf(int ms) {
  if (ms == 0) return '';
  final p = dayKeyOf(ms).split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}

String _stateOf(OOffer f, int now) {
  if (!f.active) return 'موقوف';
  if (f.to != 0 && f.to < now) return 'منتهٍ';
  if (f.from != 0 && f.from > now) return 'مجدول';
  return 'ساري';
}

Color _stateColor(String s) => s == 'ساري' ? C.ok : (s == 'مجدول' ? C.info : (s == 'موقوف' ? C.dim : C.faint));

/// يختار منتجًا من قائمة قابلة للبحث
Future<OProduct?> pickProduct(BuildContext context, AppState st) {
  var q = '';
  return showSheet<OProduct>(context, (ctx) {
    return StatefulBuilder(builder: (ctx, setS) {
      final list = st.products.where((p) => q.isEmpty || p.name.contains(q) || p.company.contains(q)).toList();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('اختر المنتج', textAlign: TextAlign.center, style: tx(18, w: FontWeight.w700)),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setS(() => q = v.trim()),
            style: tx(14.5),
            decoration: InputDecoration(hintText: 'بحث بالاسم أو الشركة', hintStyle: tx(13.5, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.lime)),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: list.length > 120 ? 120 : list.length,
              itemBuilder: (context, i) {
                final p = list[i];
                return Pressable(
                  scale: 0.98,
                  onTap: () => Navigator.of(ctx).pop(p),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14, w: FontWeight.w600)),
                              if (p.company.isNotEmpty) Text(p.company, style: tx(11, c: C.dim)),
                            ],
                          ),
                        ),
                        Text('${money(p.price)} ${st.currency}', style: tx(12.5, c: C.lime, w: FontWeight.w700)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    });
  });
}

// ───────────────────────── قائمة العروض ─────────────────────────
class OffersScreen extends StatelessWidget {
  const OffersScreen({super.key});

  Future<void> _new(BuildContext context) async {
    final k = await showSheet<String>(context, (ctx) {
      Widget tile(String kind, String sub) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pressable(
              scale: 0.98,
              onTap: () => Navigator.of(ctx).pop(kind),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.line)),
                child: Row(
                  children: <Widget>[
                    Container(width: 44, height: 44, decoration: BoxDecoration(color: _kindColor(kind).withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(_kindIcon(kind), color: _kindColor(kind))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(_kindName(kind), style: tx(15, w: FontWeight.w700)), const SizedBox(height: 2), Text(sub, style: tx(12, c: C.dim, h: 1.4))])),
                  ],
                ),
              ),
            ),
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('نوع العرض', textAlign: TextAlign.center, style: tx(18, w: FontWeight.w700)),
          const SizedBox(height: 12),
          tile('free', 'اشترِ 12 واحصل على 2 مجانًا'),
          tile('tier', 'من 24 وحدة السعر أرخص'),
          tile('bundle', 'مجموعة منتجات بسعر واحد خاص'),
        ],
      );
    });
    if (k != null && context.mounted) pushScreen(context, OfferEditScreen(kind: k));
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final all = st.offers.toList();
        int rank(OOffer f) {
          final s = _stateOf(f, now);
          return s == 'ساري' ? 0 : (s == 'مجدول' ? 1 : (s == 'موقوف' ? 2 : 3));
        }

        all.sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : (a.to == 0 ? 1 << 60 : a.to).compareTo(b.to == 0 ? 1 << 60 : b.to));
        final live = all.where((f) => _stateOf(f, now) == 'ساري').length;
        return ScreenFrame(
          st: st,
          title: 'العروض',
          child: Column(
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  children: <Widget>[
                    DCard(
                      glow: live > 0,
                      child: Row(
                        children: <Widget>[
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[const DLabel('عروض سارية الآن'), const SizedBox(height: 4), DBig('$live', size: 30)])),
                          if (live > 0) const LivePill('تظهر للمحلات'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: Text('تظهر العروض للمحلات في صفحة الطلب، ويطبّقها تطبيق العامل تلقائيًا عند البيع. يمكنك إيقاف أي عرض بلا حذف.', style: tx(12, c: C.dim, h: 1.5)),
                    ),
                    if (all.isEmpty) Padding(padding: const EdgeInsets.all(28), child: Center(child: Text('لا عروض بعد. أنشئ أول عرض ليغري المشتري.', textAlign: TextAlign.center, style: tx(13.5, c: C.faint)))),
                    for (final f in all)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _OfferTile(f: f, st: st, now: now),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: BigButton(icon: Icons.add_rounded, label: 'عرض جديد', onTap: () => _new(context)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.f, required this.st, required this.now});
  final OOffer f;
  final AppState st;
  final int now;

  @override
  Widget build(BuildContext context) {
    final s = _stateOf(f, now);
    final c = _kindColor(f.kind);
    return DCard(
      radius: 22,
      padding: const EdgeInsets.all(14),
      onTap: () => pushScreen(context, OfferEditScreen(kind: f.kind, offer: f)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(width: 42, height: 42, decoration: BoxDecoration(color: c.withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(_kindIcon(f.kind), color: c, size: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(offerTitle(st, f), style: tx(14, w: FontWeight.w700, h: 1.4)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    Tag(s, color: _stateColor(s)),
                    Tag(_kindName(f.kind), color: c),
                    if (f.to != 0) Tag('حتى ${_dateOf(f.to)}', icon: Icons.timer_outlined, color: C.dim),
                    if (f.from != 0 && f.from > now) Tag('من ${_dateOf(f.from)}', icon: Icons.schedule_rounded, color: C.info),
                  ],
                ),
              ],
            ),
          ),
          Switch(
            value: f.active,
            activeThumbColor: C.lime,
            onChanged: (v) async {
              Hx.tap();
              try {
                final raw = Map<String, dynamic>.from(f.raw)..['active'] = v;
                await st.saveOffer(OOffer.fromRow(<String, dynamic>{'id': f.id, 'data': raw}));
              } catch (e) {
                if (context.mounted) toast(context, errText(e), bad: true);
              }
            },
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── إنشاء/تعديل عرض ─────────────────────────
class OfferEditScreen extends StatefulWidget {
  const OfferEditScreen({super.key, required this.kind, this.offer});
  final String kind;
  final OOffer? offer;
  @override
  State<OfferEditScreen> createState() => _OfferEditScreenState();
}

class _OfferEditScreenState extends State<OfferEditScreen> {
  late final TextEditingController _buy;
  late final TextEditingController _free;
  late final TextEditingController _min;
  late final TextEditingController _price;
  late final TextEditingController _name;
  String _pid = '';
  final Map<String, double> _items = <String, double>{};
  bool _active = true;
  int _from = 0;
  int _to = 0;
  bool _busy = false;

  String get _kind => widget.kind;

  @override
  void initState() {
    super.initState();
    final f = widget.offer;
    _pid = f?.pid ?? '';
    _buy = TextEditingController(text: f != null && f.buy > 0 ? qtyStr(f.buy) : '');
    _free = TextEditingController(text: f != null && f.free > 0 ? qtyStr(f.free) : '');
    _min = TextEditingController(text: f != null && f.minQty > 0 ? qtyStr(f.minQty) : '');
    _price = TextEditingController(text: f != null && f.price > 0 ? qtyStr(f.price) : '');
    _name = TextEditingController(text: f?.name ?? '');
    if (f != null) {
      for (final i in f.items) {
        _items[i.pid] = i.qty;
      }
      _active = f.active;
      _from = f.from;
      _to = f.to;
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_buy, _free, _min, _price, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  int _endOfDay(String day) => dayStartMs(day) + 86400000 - 1;

  Future<void> _pickDate(bool end) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now.add(Duration(days: end ? 7 : 1)),
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d == null) return;
    final key = '${d.year}-${two(d.month)}-${two(d.day)}';
    setState(() {
      if (end) {
        _to = _endOfDay(key);
      } else {
        _from = dayStartMs(key);
      }
    });
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    String? bad;
    final buy = parseNum(_buy.text);
    final free = parseNum(_free.text);
    final minQ = parseNum(_min.text);
    final price = parseNum(_price.text);
    if (_kind == 'free') {
      if (_pid.isEmpty) bad = 'اختر المنتج';
      if (bad == null && (buy <= 0 || free <= 0)) bad = 'اكتب كمية الشراء والكمية المجانية';
    } else if (_kind == 'tier') {
      if (_pid.isEmpty) bad = 'اختر المنتج';
      if (bad == null && (minQ <= 0 || price <= 0)) bad = 'اكتب الكمية الدنيا والسعر';
      final p = st.productById(_pid);
      if (bad == null && p != null && price >= p.price) bad = 'السعر يجب أن يكون أقل من السعر العادي (${money(p.price)})';
    } else {
      if (_name.text.trim().isEmpty) bad = 'اكتب اسم الباقة';
      if (bad == null && _items.isEmpty) bad = 'أضف منتجًا واحدًا على الأقل';
      if (bad == null && price <= 0) bad = 'اكتب سعر الباقة';
    }
    if (bad == null && _to != 0 && _from != 0 && _to < _from) bad = 'تاريخ النهاية قبل البداية';
    if (bad != null) {
      toast(context, bad, bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final f = widget.offer;
      final o = OOffer(
        id: f?.id ?? uid('o'),
        kind: _kind,
        active: _active,
        from: _from,
        to: _to,
        pid: _kind == 'bundle' ? '' : _pid,
        buy: buy,
        free: free,
        minQty: minQ,
        price: price,
        name: _name.text.trim(),
        items: <OfferItem>[for (final e in _items.entries) OfferItem(e.key, e.value)],
        raw: f?.raw ?? kNoRaw,
      );
      await st.saveOffer(o);
      Hx.heartbeat();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final st = Ctx.of(context).st;
    final ok = await confirmBox(context, 'حذف العرض؟', 'يختفي من صفحة الطلب ومن تطبيق العامل.', ok: 'حذف', danger: true);
    if (!ok) return;
    try {
      await st.deleteOffer(widget.offer!.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Widget _productBox(AppState st, String pid, VoidCallback onPick) {
    final p = pid.isEmpty ? null : st.productById(pid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Pressable(
        scale: 0.98,
        onTap: onPick,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Row(
            children: <Widget>[
              const Icon(Icons.inventory_2_rounded, color: C.lime, size: 21),
              const SizedBox(width: 12),
              Expanded(child: Text(p == null ? 'اختر المنتج' : '${p.name}  ·  ${money(p.price)} ${st.currency}', style: tx(14.5, c: p == null ? C.faint : C.text))),
              const Icon(Icons.expand_more_rounded, color: C.dim),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final isNew = widget.offer == null;
    final p = _pid.isEmpty ? null : st.productById(_pid);
    var listSum = 0.0;
    for (final e in _items.entries) {
      listSum += (st.productById(e.key)?.price ?? 0) * e.value;
    }
    final bundlePrice = parseNum(_price.text);
    return ScreenFrame(
      st: st,
      title: isNew ? 'عرض جديد' : 'تعديل العرض',
      actions: <Widget>[if (!isNew) topIcon(Icons.delete_outline_rounded, _delete, tip: 'حذف')],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(width: 40, height: 40, decoration: BoxDecoration(color: _kindColor(_kind).withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(_kindIcon(_kind), color: _kindColor(_kind))),
              const SizedBox(width: 10),
              Text(_kindName(_kind), style: tx(17, w: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 16),
          if (_kind == 'free') ...<Widget>[
            _productBox(st, _pid, () async {
              final x = await pickProduct(context, st);
              if (x != null) setState(() => _pid = x.id);
            }),
            Row(children: <Widget>[
              Expanded(child: Field(ctl: _buy, label: 'اشترِ (وحدة)', icon: Icons.shopping_cart_rounded, number: true, ltr: true, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 10),
              Expanded(child: Field(ctl: _free, label: 'مجانًا (وحدة)', icon: Icons.card_giftcard_rounded, number: true, ltr: true, onChanged: (_) => setState(() {}))),
            ]),
            if (parseNum(_buy.text) > 0 && parseNum(_free.text) > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassBox(
                  tint: C.orange,
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Text('اشترِ ${qtyStr(parseNum(_buy.text))} ${p?.name ?? ''} واحصل على ${qtyStr(parseNum(_free.text))} مجانًا. يتكرر كل مرة تتم فيها الكمية (24 → ضعف المجاني). المجاني يُخصم من مخزون السيارة أيضًا.', style: tx(12.5, h: 1.5)),
                ),
              ),
          ] else if (_kind == 'tier') ...<Widget>[
            _productBox(st, _pid, () async {
              final x = await pickProduct(context, st);
              if (x != null) setState(() => _pid = x.id);
            }),
            Row(children: <Widget>[
              Expanded(child: Field(ctl: _min, label: 'من كمية (وحدة)', icon: Icons.stacked_bar_chart_rounded, number: true, ltr: true, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 10),
              Expanded(child: Field(ctl: _price, label: 'سعر الوحدة', icon: Icons.sell_rounded, number: true, ltr: true, onChanged: (_) => setState(() {}))),
            ]),
            if (p != null && parseNum(_price.text) > 0 && parseNum(_price.text) < p.price)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassBox(
                  tint: C.lime,
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Text('السعر العادي ${money(p.price)} ← ${money(parseNum(_price.text))} (خصم ${((1 - parseNum(_price.text) / p.price) * 100).toStringAsFixed(0)}%) عند ${qtyStr(parseNum(_min.text))} وحدة فأكثر.', style: tx(12.5, h: 1.5)),
                ),
              ),
          ] else ...<Widget>[
            Field(ctl: _name, label: 'اسم الباقة', icon: Icons.inventory_rounded, hint: 'مثال: باقة النظافة الأسبوعية'),
            for (final e in _items.entries.toList())
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text(st.productById(e.key)?.name ?? 'منتج محذوف', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w600))),
                    IconButton(
                      onPressed: () => setState(() {
                        if (e.value <= 1) {
                          _items.remove(e.key);
                        } else {
                          _items[e.key] = e.value - 1;
                        }
                      }),
                      icon: const Icon(Icons.remove_circle_outline_rounded, color: C.dim)),
                    SizedBox(width: 34, child: Center(child: Text(qtyStr(e.value), style: tx(15, w: FontWeight.w700)))),
                    IconButton(onPressed: () => setState(() => _items[e.key] = e.value + 1), icon: const Icon(Icons.add_circle_rounded, color: C.lime)),
                  ],
                ),
              ),
            _QuickAdd(
              label: 'إضافة منتج للباقة',
              onTap: () async {
                final x = await pickProduct(context, st);
                if (x != null) setState(() => _items[x.id] = (_items[x.id] ?? 0) + 1);
              },
            ),
            const SizedBox(height: 12),
            Field(ctl: _price, label: 'سعر الباقة الإجمالي (${st.currency})', icon: Icons.sell_rounded, number: true, ltr: true, onChanged: (_) => setState(() {})),
            if (listSum > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassBox(
                  tint: bundlePrice > 0 && bundlePrice < listSum ? C.lime : C.warn,
                  radius: 16,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    bundlePrice > 0 && bundlePrice < listSum
                        ? 'مجموع الأسعار العادية ${money(listSum)} ← الباقة ${money(bundlePrice)} (توفير ${money(listSum - bundlePrice)}).'
                        : 'مجموع الأسعار العادية ${money(listSum)}. اجعل سعر الباقة أقل منه ليكون العرض مغريًا.',
                    style: tx(12.5, h: 1.5),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 4),
          const SectionHead('المدة'),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(child: _DateBtn(label: 'يبدأ', value: _from == 0 ? 'فورًا' : _dateOf(_from), onTap: () => _pickDate(false), onClear: _from == 0 ? null : () => setState(() => _from = 0))),
              const SizedBox(width: 8),
              Expanded(child: _DateBtn(label: 'ينتهي', value: _to == 0 ? 'بلا نهاية' : _dateOf(_to), onTap: () => _pickDate(true), onClear: _to == 0 ? null : () => setState(() => _to = 0))),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final d in <int>[1, 3, 7, 30])
                Chip2(label: d == 1 ? 'اليوم فقط' : (d == 7 ? 'أسبوع' : (d == 30 ? 'شهر' : '$d أيام')), on: false, onTap: () => setState(() => _to = _endOfDay(addDays(todayKey(), d - 1)))),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            activeThumbColor: C.lime,
            contentPadding: EdgeInsets.zero,
            title: Text('العرض مفعّل', style: tx(14.5)),
          ),
          const SizedBox(height: 10),
          BigButton(icon: Icons.check_rounded, label: isNew ? 'إنشاء العرض' : 'حفظ', busy: _busy, onTap: _save),
        ],
      ),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  const _QuickAdd({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(color: C.lime.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.lime.withValues(alpha: 0.3))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[const Icon(Icons.add_rounded, color: C.lime, size: 20), const SizedBox(width: 6), Text(label, style: tx(13.5, c: C.lime, w: FontWeight.w600))]),
      ),
    );
  }
}

class _DateBtn extends StatelessWidget {
  const _DateBtn({required this.label, required this.value, required this.onTap, this.onClear});
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.97,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: Row(
          children: <Widget>[
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[DLabel(label), const SizedBox(height: 2), Text(value, style: tx(14, w: FontWeight.w600))])),
            if (onClear != null) GestureDetector(onTap: onClear, child: const Icon(Icons.close_rounded, color: C.dim, size: 18)),
          ],
        ),
      ),
    );
  }
}
