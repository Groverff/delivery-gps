import 'package:flutter/material.dart';

import 'fx.dart';
import 'ctx.dart';
import 'haptics.dart';
import 'home.dart';
import 'omodels.dart';
import 'photo.dart';
import 'photo_pick.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

// ───────────────────────── كتالوج المنتجات ─────────────────────────
class ProductsTab extends StatefulWidget {
  const ProductsTab({super.key});
  @override
  State<ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<ProductsTab> {
  final TextEditingController _q = TextEditingController();
  String _cat = '';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final q = _q.text.trim().toLowerCase();
        final cats = <String>{for (final p in st.products) if (p.cat.isNotEmpty) p.cat}.toList()..sort();
        final list = st.products.where((p) {
          if (_cat.isNotEmpty && p.cat != _cat) return false;
          if (q.isEmpty) return true;
          return '${p.name} ${p.company} ${p.cat}'.toLowerCase().contains(q);
        }).toList();
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 10, 0),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text('المنتجات', style: tx(22, w: FontWeight.w700))),
                  topIcon(Icons.add_photo_alternate_rounded, () => pushScreen(context, const ProductFormScreen())),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: TextField(
                controller: _q,
                onChanged: (_) => setState(() {}),
                style: tx(14.5),
                decoration: InputDecoration(hintText: 'ابحث عن منتج', hintStyle: tx(13.5, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim), isDense: true),
              ),
            ),
            if (cats.isNotEmpty)
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: <Widget>[
                    Chip2(label: 'الكل (${st.products.length})', on: _cat.isEmpty, onTap: () => setState(() => _cat = '')),
                    for (final c in cats) Chip2(label: c, on: _cat == c, onTap: () => setState(() => _cat = _cat == c ? '' : c)),
                  ],
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? EmptyState(
                      icon: Icons.inventory_2_rounded,
                      title: st.products.isEmpty ? 'لا توجد منتجات بعد' : 'لا نتائج',
                      hint: st.products.isEmpty ? 'أضف منتجًا بصورته وسعره، وسيراه العامل ويعرضه على الزبون.' : '',
                      action: st.products.isEmpty ? SizedBox(width: 220, child: BigButton(icon: Icons.add_photo_alternate_rounded, label: 'إضافة منتج', height: 50, onTap: () => pushScreen(context, const ProductFormScreen()))) : null,
                    )
                  : RefreshIndicator(
                      color: C.glow,
                      backgroundColor: C.surface2,
                      onRefresh: () => st.sync(),
                      child: GridView.count(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.66,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                        children: <Widget>[for (final p in list) _ProductCard(p: p, st: st)],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.p, required this.st});
  final OProduct p;
  final AppState st;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        Hx.light();
        pushScreen(context, ProductScreen(id: p.id));
      },
      child: GlassBox(
        radius: 22,
        padding: const EdgeInsets.all(10),
        child: LayoutBuilder(
          builder: (context, c) {
            final side = c.maxWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Stack(
                  children: <Widget>[
                    PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: side, radius: 16),
                    if (p.lowStock) PositionedDirectional(top: 6, end: 6, child: const Tag('قارب على النفاد', color: C.warn)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w600, h: 1.3)),
                const Spacer(),
                Row(
                  children: <Widget>[
                    Text('${money(p.price)} ${st.currency}', style: tx(14, w: FontWeight.w700, c: C.glow)),
                    const Spacer(),
                    Text('${qtyStr(p.stock)} ${p.unit}', style: tx(10.5, c: C.dim)),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────── صفحة منتج ─────────────────────────
class ProductScreen extends StatelessWidget {
  const ProductScreen({super.key, required this.id});
  final String id;

  Future<void> _delete(BuildContext context, AppState st, OProduct p) async {
    final ok = await confirmBox(context, 'حذف ${p.name}؟', 'يُخفى المنتج من القوائم. المبيعات السابقة تبقى محفوظة.', ok: 'حذف', danger: true);
    if (!ok || !context.mounted) return;
    try {
      await st.deleteProduct(p.id);
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final p = st.productById(id);
        if (p == null) {
          return ScreenFrame(st: st, title: 'منتج', child: const EmptyState(icon: Icons.inventory_2_rounded, title: 'لم يعد هذا المنتج موجودًا'));
        }
        final side = MediaQuery.of(context).size.width - 32;
        return ScreenFrame(
          st: st,
          title: p.name,
          actions: <Widget>[topIcon(Icons.edit_rounded, () => pushScreen(context, ProductFormScreen(product: p)))],
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: side, radius: 28, viewer: true, title: p.name),
              const SizedBox(height: 14),
              Text(p.name, style: tx(22, w: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
                if (p.company.isNotEmpty) Tag(p.company, color: C.violetL, icon: Icons.business_rounded),
                if (p.cat.isNotEmpty) Tag(p.cat, color: C.dim, icon: Icons.category_rounded),
                Tag(p.unit, color: C.dim, icon: Icons.straighten_rounded),
                if (p.hasBox) Tag('الصندوق = ${qtyStr(p.perBox)} ${p.unit}', color: C.violetL, icon: Icons.inventory_rounded),
                if (p.lowStock) const Tag('قارب على النفاد', color: C.warn, icon: Icons.warning_amber_rounded),
              ]),
              const SizedBox(height: 14),
              Row(children: <Widget>[
                Kpi(icon: Icons.sell_rounded, value: money(p.price), caption: 'سعر البيع', color: C.glow),
                const SizedBox(width: 10),
                Kpi(icon: Icons.shopping_cart_checkout_rounded, value: money(p.cost), caption: 'التكلفة', color: C.dim),
                const SizedBox(width: 10),
                Kpi(icon: Icons.percent_rounded, value: '${p.margin.toStringAsFixed(0)}%', caption: 'الهامش', color: p.margin > 0 ? C.ok : C.bad),
              ]),
              const SizedBox(height: 10),
              Row(children: <Widget>[
                Kpi(icon: Icons.warehouse_rounded, value: '${qtyStr(p.stock)} ${p.unit}', caption: 'في المستودع', color: p.lowStock ? C.warn : C.violetL),
                if (st.inVansTotal(p.id) > 0) ...<Widget>[const SizedBox(width: 10), Kpi(icon: Icons.local_shipping_rounded, value: qtyStr(st.inVansTotal(p.id)), caption: 'في السيارات', color: C.ok)],
                if (p.min > 0) ...<Widget>[const SizedBox(width: 10), Kpi(icon: Icons.notifications_active_rounded, value: qtyStr(p.min), caption: 'حدّ التنبيه', color: C.dim)],
              ]),
              const SizedBox(height: 16),
              if (p.photo.isNotEmpty)
                BigButton(
                  icon: Icons.ios_share_rounded,
                  label: 'إرسال صورة المنتج',
                  onTap: () async {
                    final ok = await sharePhoto(p.photo, text: '${p.name}${p.company.isEmpty ? '' : ' - ${p.company}'}\n${money(p.price)} ${st.currency}');
                    if (!ok && context.mounted) toast(context, 'تعذّر إرسال الصورة', bad: true);
                  },
                ),
              const SizedBox(height: 18),
              Pressable(onTap: () => _delete(context, st, p), child: Center(child: Text('حذف المنتج', style: tx(13.5, c: C.bad)))),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── نموذج منتج ─────────────────────────
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});
  final OProduct? product;
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _company;
  late final TextEditingController _cat;
  late final TextEditingController _unit;
  late final TextEditingController _price;
  late final TextEditingController _cost;
  late final TextEditingController _stock;
  late final TextEditingController _min;
  late final TextEditingController _perBox;
  late final PhotoDraft _photo;
  double _tva = -1;
  String _badge = '';
  bool _web = true;
  bool _busy = false;

  String _n(double v) => v == 0 ? '' : qtyStr(v);

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _company = TextEditingController(text: p?.company ?? '');
    _cat = TextEditingController(text: p?.cat ?? '');
    _unit = TextEditingController(text: p?.unit ?? 'قطعة');
    _price = TextEditingController(text: _n(p?.price ?? 0));
    _cost = TextEditingController(text: _n(p?.cost ?? 0));
    _stock = TextEditingController(text: _n(p?.stock ?? 0));
    _min = TextEditingController(text: _n(p?.min ?? 0));
    _perBox = TextEditingController(text: _n(p?.perBox ?? 0));
    _photo = PhotoDraft(p?.photo ?? '');
    _tva = p?.tva ?? -1;
    _badge = p?.badge ?? '';
    _web = p?.webOn ?? true;
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_name, _company, _cat, _unit, _price, _cost, _stock, _min, _perBox]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _rawWith(Map<String, dynamic> raw) {
    final m = <String, dynamic>{...raw};
    if (_badge.isEmpty) {
      m.remove('badge');
    } else {
      m['badge'] = _badge;
    }
    if (_web) {
      m.remove('web');
    } else {
      m['web'] = 'false';
    }
    return m;
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    final name = _name.text.trim();
    final price = parseNum(_price.text);
    if (name.isEmpty) {
      toast(context, 'اكتب اسم المنتج', bad: true);
      return;
    }
    if (price <= 0) {
      toast(context, 'اكتب سعر البيع', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final old = widget.product;
      final id = old?.id ?? uid('p');
      final path = await commitPhoto(st, _photo, 'products', id);
      final p = OProduct(
        id: id,
        name: name,
        unit: _unit.text.trim().isEmpty ? 'قطعة' : _unit.text.trim(),
        cat: _cat.text.trim(),
        company: _company.text.trim(),
        price: price,
        cost: parseNum(_cost.text),
        stock: parseNum(_stock.text),
        min: parseNum(_min.text),
        perBox: parseNum(_perBox.text) >= 2 ? parseNum(_perBox.text) : 0,
        photo: path,
        tva: _tva,
        raw: _rawWith(old?.raw ?? kNoRaw),
      );
      await st.saveProduct(p);
      await cleanupPhoto(st, _photo, path);
      Hx.heartbeat();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final isNew = widget.product == null;
    return ScreenFrame(
      st: st,
      title: isNew ? 'منتج جديد' : 'تعديل المنتج',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: <Widget>[
          PhotoField(draft: _photo, icon: Icons.inventory_2_rounded, color: C.violetL, label: 'صورة المنتج', size: 132),
          const SizedBox(height: 6),
          Center(child: Text('صورة واضحة للعبوة — يعرضها العامل على الزبون', style: tx(11.5, c: C.faint))),
          const SizedBox(height: 16),
          Field(ctl: _name, label: 'اسم المنتج', icon: Icons.inventory_2_rounded),
          Field(ctl: _company, label: 'الشركة / العلامة (اختياري)', icon: Icons.business_rounded),
          Row(children: <Widget>[
            Expanded(child: Field(ctl: _unit, label: 'الوحدة', icon: Icons.straighten_rounded)),
            const SizedBox(width: 10),
            Expanded(child: Field(ctl: _cat, label: 'الفئة', icon: Icons.category_rounded)),
          ]),
          Row(children: <Widget>[
            Expanded(child: Field(ctl: _price, label: 'سعر البيع (${st.currency})', icon: Icons.sell_rounded, number: true, ltr: true)),
            const SizedBox(width: 10),
            Expanded(child: Field(ctl: _cost, label: 'سعر التكلفة', icon: Icons.shopping_cart_checkout_rounded, number: true, ltr: true)),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('نسبة TVA في الفاتورة', style: tx(12.5, c: C.dim)),
                Chip2(label: 'الافتراضية', on: _tva < 0, onTap: () => setState(() => _tva = -1)),
                Chip2(label: '19%', on: _tva == 19, onTap: () => setState(() => _tva = 19)),
                Chip2(label: '9%', on: _tva == 9, onTap: () => setState(() => _tva = 9)),
                Chip2(label: 'معفى 0%', on: _tva == 0, onTap: () => setState(() => _tva = 0)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('شارة للمشتري', style: tx(12.5, c: C.dim)),
                Chip2(label: 'بلا', on: _badge.isEmpty, onTap: () => setState(() => _badge = '')),
                Chip2(label: 'جديد', on: _badge == 'new', onTap: () => setState(() => _badge = 'new')),
                Chip2(label: 'الأكثر مبيعًا', on: _badge == 'hot', onTap: () => setState(() => _badge = 'hot')),
                Chip2(label: 'كمية محدودة', on: _badge == 'limited', onTap: () => setState(() => _badge = 'limited')),
              ],
            ),
          ),
          FxSwitchTile(
            value: _web,
            onChanged: (v) => setState(() => _web = v),
            contentPadding: EdgeInsets.zero,
            title: Text('يظهر في صفحة الطلب عن بُعد', style: tx(14.5)),
          ),
          Field(ctl: _perBox, label: 'عدد القطع في الصندوق (اختياري)', icon: Icons.inventory_rounded, number: true, ltr: true, hint: 'مثلًا 6 — يتيح للعامل البيع بالصندوق'),
          Row(children: <Widget>[
            Expanded(child: Field(ctl: _stock, label: isNew ? 'الكمية في المستودع' : 'المخزون في المستودع', icon: Icons.warehouse_rounded, number: true, ltr: true)),
            const SizedBox(width: 10),
            Expanded(child: Field(ctl: _min, label: 'حدّ التنبيه', icon: Icons.notifications_active_rounded, number: true, ltr: true)),
          ]),
          const SizedBox(height: 10),
          BigButton(icon: Icons.check_rounded, label: isNew ? 'إضافة المنتج' : 'حفظ', busy: _busy, onTap: _save),
        ],
      ),
    );
  }
}
