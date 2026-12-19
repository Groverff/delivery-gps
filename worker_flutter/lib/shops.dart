import 'package:flutter/material.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'io.dart';
import 'kinds.dart';
import 'map_screen.dart';
import 'models.dart';
import 'receipt_screen.dart';
import 'sell.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

class ShopsTab extends StatefulWidget {
  const ShopsTab({super.key});
  @override
  State<ShopsTab> createState() => _ShopsTabState();
}

class _ShopsTabState extends State<ShopsTab> {
  String _q = '';
  String _kind = '';
  bool _byOrder = true;

  List<Shop> _sorted(AppState st) {
    final q = _q.trim();
    bool hit(Shop s) => q.isEmpty || s.name.contains(q) || s.owner.contains(q) || s.phone.contains(q) || s.address.contains(q) || s.unit.contains(q);
    // الوضع العادي: محلات المول تظهر داخل المول فقط. مع البحث أو التصفية تظهر كلها.
    final flat = q.isNotEmpty || _kind.isNotEmpty;
    var list = st.shops.where((s) {
      if (!hit(s)) return false;
      if (_kind.isNotEmpty && s.kind != _kind) return false;
      if (!flat && s.parentId.isNotEmpty && st.shopById(s.parentId) != null) return false;
      return true;
    }).toList();
    if (_byOrder) {
      final f = st.lastFix.value;
      final withLoc = list.where((s) => s.hasLocation).toList();
      final noLoc = list.where((s) => !s.hasLocation).toList();
      final lat = f?.lat ?? (withLoc.isNotEmpty ? withLoc.first.lat : 0.0);
      final lng = f?.lng ?? (withLoc.isNotEmpty ? withLoc.first.lng : 0.0);
      final ids = bestOrder(lat, lng, withLoc.map((s) => GeoPt(s.id, s.lat, s.lng)).toList());
      final byId = <String, Shop>{for (final s in withLoc) s.id: s};
      list = <Shop>[for (final id in ids) byId[id]!, ...noLoc];
    } else {
      list.sort((a, b) => a.name.compareTo(b.name));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final list = _sorted(st);
        final f = st.lastFix.value;
        final kinds = <String>{for (final x in st.shops) x.kind};
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _q = v),
                      style: tx(14.5),
                      decoration: InputDecoration(hintText: 'ابحث عن محل أو مول…', hintStyle: tx(14, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconAction(
                    icon: _byOrder ? Icons.route_rounded : Icons.sort_by_alpha_rounded,
                    size: 50,
                    onTap: () => setState(() => _byOrder = !_byOrder),
                  ),
                  const SizedBox(width: 8),
                  IconAction(
                    icon: Icons.add_business_rounded,
                    size: 50,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AddShopScreen())),
                  ),
                ],
              ),
            ),
            if (kinds.length > 1)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: <Widget>[
                    KindChip(label: 'الكل', icon: Icons.apps_rounded, color: C.violet, on: _kind.isEmpty, onTap: () => setState(() => _kind = '')),
                    for (final k in kKinds.where((k) => kinds.contains(k.id)))
                      KindChip(label: k.short, icon: k.icon, color: k.color, on: _kind == k.id, onTap: () => setState(() => _kind = _kind == k.id ? '' : k.id)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: <Widget>[
                  Icon(_byOrder ? Icons.auto_awesome_rounded : Icons.sort_by_alpha_rounded, size: 14, color: C.glow),
                  const SizedBox(width: 6),
                  Text(_byOrder ? 'مرتّبة بأفضل مسار زيارة من موقعك' : 'مرتّبة أبجديًا', style: tx(11.5, c: C.dim)),
                  const Spacer(),
                  Text('${list.length}', style: tx(11.5, c: C.dim)),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text('لا نتائج', style: tx(14, c: C.dim)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _ShopTile(shop: list[i], st: st, fix: f, index: _byOrder ? i + 1 : null),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class KindChip extends StatelessWidget {
  const KindChip({super.key, required this.label, required this.icon, required this.color, required this.on, required this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Pressable(
        scale: 0.96,
        onTap: () {
          Hx.light();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: 0.26) : C.surface2,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? color : C.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 16, color: on ? color : C.dim),
              const SizedBox(width: 6),
              Text(label, style: tx(12.5, c: on ? C.text : C.dim, w: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShopTile extends StatelessWidget {
  const _ShopTile({required this.shop, required this.st, required this.fix, this.index, this.hideMall = false});
  final Shop shop;
  final AppState st;
  final Fix? fix;
  final int? index;
  final bool hideMall;

  @override
  Widget build(BuildContext context) {
    final k = kindOf(shop.kind);
    final bal = shop.isMall ? st.mallBalance(shop.id) : st.balanceOf(shop.id);
    final d = (fix != null && shop.hasLocation) ? hav(fix!.lat, fix!.lng, shop.lat, shop.lng) : null;
    final mall = shop.inMall ? st.shopById(shop.parentId) : null;
    final stores = shop.isMall ? st.storesOf(shop.id).length : 0;
    final sub = shop.isMall
        ? (stores == 0 ? 'لا محلات بعد' : '$stores محل داخله')
        : <String>[
            if (mall != null && !hideMall) 'داخل ${mall.name}',
            if (shop.unit.isNotEmpty) shop.unit,
            if (shop.owner.isNotEmpty) shop.owner else if (shop.address.isNotEmpty) shop.address,
          ].join(' • ');
    void open() {
      if (shop.isMall) {
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MallScreen(mall: shop)));
      } else {
        showShopSheet(context, shop);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey<String>('shop-${shop.id}'),
        direction: DismissDirection.horizontal,
        background: _swipeBg(shop.isMall ? Icons.local_mall_rounded : Icons.shopping_cart_rounded, C.violet, AlignmentDirectional.centerStart),
        secondaryBackground: _swipeBg(Icons.navigation_rounded, C.ok, AlignmentDirectional.centerEnd),
        confirmDismiss: (dir) async {
          Hx.light();
          if (dir == DismissDirection.startToEnd) {
            if (shop.isMall) {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MallScreen(mall: shop)));
            } else {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellScreen(shop: shop)));
            }
          } else {
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapScreen(destination: shop)));
          }
          return false;
        },
        child: Pressable(
          onTap: open,
          onLongPress: () {
            Hx.light();
            _quickPreview(context, st, shop);
          },
          child: GlassBox(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            radius: 20,
            child: Row(
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: k.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                      child: Icon(k.icon, color: k.color, size: 23),
                    ),
                    if (index != null)
                      PositionedDirectional(
                        top: -6,
                        end: -6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: C.violet, borderRadius: BorderRadius.circular(10)),
                          child: Text('$index', style: tx(10.5, w: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(shop.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(15, w: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    if (bal > 0) Tag(money(bal), color: C.warn),
                    if (d != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(distStr(d), style: tx(11, c: C.dim))),
                  ],
                ),
                if (shop.isMall) const Padding(padding: EdgeInsetsDirectional.only(start: 6), child: Icon(Icons.chevron_left_rounded, color: C.dim)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _swipeBg(IconData icon, Color color, AlignmentGeometry al) {
    return Container(
      alignment: al,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(20)),
      child: Icon(icon, color: color, size: 28),
    );
  }
}

void _quickPreview(BuildContext context, AppState st, Shop shop) {
  final last = st.sales.where((s) => s.shopId == shop.id).toList();
  final stores = shop.isMall ? st.storesOf(shop.id) : <Shop>[];
  showSheet<void>(context, (ctx) {
    final bal = shop.isMall ? st.mallBalance(shop.id) : st.balanceOf(shop.id);
    final k = kindOf(shop.kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(children: <Widget>[const Icon(Icons.visibility_rounded, color: C.glow, size: 18), const SizedBox(width: 8), Text('معاينة سريعة', style: tx(12.5, c: C.dim))]),
        const SizedBox(height: 8),
        Text(shop.name, style: tx(19, w: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
          Tag(k.short, color: k.color, icon: k.icon),
          Tag(bal > 0 ? 'عليه ${money(bal)} ${st.currency}' : 'لا دين', color: bal > 0 ? C.warn : C.ok, icon: Icons.account_balance_wallet_outlined),
          if (shop.phone.isNotEmpty) Tag(shop.phone, icon: Icons.phone_rounded),
        ]),
        const SizedBox(height: 12),
        if (shop.isMall) ...<Widget>[
          if (stores.isEmpty)
            Text('لا محلات داخل هذا المول بعد.', style: tx(13, c: C.dim))
          else
            for (final x in stores.take(6)) Text('• ${x.name}${x.unit.isEmpty ? '' : '  (${x.unit})'}', style: tx(13.5)),
          if (stores.length > 6) Text('و${stores.length - 6} أخرى…', style: tx(12, c: C.dim)),
        ] else if (last.isEmpty)
          Text('لا مبيعات سابقة لهذا المحل.', style: tx(13, c: C.dim))
        else ...<Widget>[
          Text('آخر بيع: ${dmy(last.first.time)}', style: tx(12.5, c: C.dim)),
          const SizedBox(height: 6),
          for (final l in last.first.lines.take(5)) Text('• ${l.name} × ${qtyStr(l.qty)}', style: tx(13.5)),
        ],
        if (shop.notes.isNotEmpty) ...<Widget>[const SizedBox(height: 10), Text(shop.notes, style: tx(12.5, c: C.dim, h: 1.5))],
        const SizedBox(height: 6),
      ],
    );
  });
}

void showShopSheet(BuildContext context, Shop shop) {
  final st = Ctx.of(context).st;
  showSheet<void>(context, (ctx) {
    final k = kindOf(shop.kind);
    final mall = shop.inMall ? st.shopById(shop.parentId) : null;
    final bal = shop.isMall ? st.mallBalance(shop.id) : st.balanceOf(shop.id);
    final last = st.sales.where((s) => s.shopId == shop.id).take(3).toList();
    void push(Widget w) {
      Navigator.of(ctx).pop();
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: k.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(13)),
              child: Icon(k.icon, color: k.color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(shop.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(20, w: FontWeight.w700))),
          ],
        ),
        const SizedBox(height: 6),
        if (shop.owner.isNotEmpty || shop.address.isNotEmpty) Text(<String>[if (shop.owner.isNotEmpty) shop.owner, if (shop.address.isNotEmpty) shop.address].join(' • '), style: tx(12.5, c: C.dim)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
          Tag(k.short, color: k.color, icon: k.icon),
          if (mall != null) Tag('داخل ${mall.name}${shop.unit.isEmpty ? '' : ' · ${shop.unit}'}', color: C.pink, icon: Icons.local_mall_rounded),
          Tag(bal > 0 ? 'عليه ${money(bal)} ${st.currency}' : (bal < 0 ? 'له ${money(-bal)} ${st.currency}' : 'لا دين'), color: bal > 0 ? C.warn : C.ok, icon: Icons.account_balance_wallet_outlined),
          if (shop.phone.isNotEmpty) Tag(shop.phone, icon: Icons.phone_rounded),
        ]),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: shop.isMall
              ? <Widget>[
                  IconAction(icon: Icons.navigation_rounded, label: 'توجّه', primary: true, onTap: shop.hasLocation ? () => push(MapScreen(destination: shop)) : null),
                  IconAction(icon: Icons.storefront_rounded, label: 'المحلات', onTap: () => push(MallScreen(mall: shop))),
                  IconAction(icon: Icons.add_business_rounded, label: 'محل جديد', onTap: () => push(AddShopScreen(parent: shop))),
                  IconAction(icon: Icons.phone_rounded, label: 'اتصال', onTap: shop.phone.isEmpty ? null : () => Io.call(shop.phone)),
                ]
              : <Widget>[
                  IconAction(icon: Icons.navigation_rounded, label: 'توجّه', primary: true, onTap: shop.hasLocation ? () => push(MapScreen(destination: shop)) : null),
                  IconAction(icon: Icons.shopping_cart_rounded, label: 'بيع', onTap: () => push(SellScreen(shop: shop))),
                  IconAction(icon: Icons.payments_rounded, label: 'تحصيل', onTap: () => push(CollectScreen(shop: shop))),
                  IconAction(icon: Icons.phone_rounded, label: 'اتصال', onTap: shop.phone.isEmpty ? null : () => Io.call(shop.phone)),
                ],
        ),
        if (last.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          Text('آخر الوصولات', style: tx(12.5, c: C.dim, w: FontWeight.w600)),
          const SizedBox(height: 6),
          for (final s in last)
            Pressable(
              onTap: () => push(ReceiptScreen(sale: s)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: <Widget>[
                  const Icon(Icons.receipt_long_rounded, size: 18, color: C.violetL),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${dmy(s.time)}  ${hhmm(s.time)}', style: tx(13))),
                  Text('${money(s.total)} ${st.currency}', style: tx(13.5, w: FontWeight.w700)),
                ]),
              ),
            ),
        ],
        const SizedBox(height: 4),
      ],
    );
  });
}

// ───────────────────────── المول: محلاته ─────────────────────────
class MallScreen extends StatelessWidget {
  const MallScreen({super.key, required this.mall});
  final Shop mall;

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: mall.name,
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final stores = st.storesOf(mall.id)..sort((a, b) => a.name.compareTo(b.name));
          final bal = st.mallBalance(mall.id);
          final f = st.lastFix.value;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
            children: <Widget>[
              GlassBox(
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.local_mall_rounded, color: C.pink, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          Tag('${stores.length} محل', color: C.pink, icon: Icons.storefront_rounded),
                          Tag(bal > 0 ? 'الدين ${money(bal)} ${st.currency}' : 'لا دين', color: bal > 0 ? C.warn : C.ok, icon: Icons.account_balance_wallet_outlined),
                        ],
                      ),
                    ),
                    IconAction(
                      icon: Icons.navigation_rounded,
                      size: 46,
                      primary: true,
                      onTap: mall.hasLocation ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapScreen(destination: mall))) : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (stores.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: Text('لا محلات داخل هذا المول بعد.\nأضف أول محل.', textAlign: TextAlign.center, style: tx(14, c: C.dim, h: 1.6))),
                )
              else
                for (final s in stores) _ShopTile(shop: s, st: st, fix: f, hideMall: true),
              const SizedBox(height: 10),
              BigButton(
                icon: Icons.add_business_rounded,
                label: 'إضافة محل داخل المول',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddShopScreen(parent: mall))),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ───────────────────────── إضافة مكان ─────────────────────────
class AddShopScreen extends StatefulWidget {
  const AddShopScreen({super.key, this.parent});
  final Shop? parent; // عند الفتح من داخل مول
  @override
  State<AddShopScreen> createState() => _AddShopScreenState();
}

class _AddShopScreenState extends State<AddShopScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _owner = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _addr = TextEditingController();
  final TextEditingController _unit = TextEditingController();
  String _kind = 'shop';
  Shop? _parent;

  @override
  void initState() {
    super.initState();
    _parent = widget.parent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Ctx.of(context).tracker.setUi(true);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _phone.dispose();
    _addr.dispose();
    _unit.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController c, String hint, IconData icon, {TextInputType? type}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(controller: c, keyboardType: type, style: tx(14.5), decoration: InputDecoration(hintText: hint, hintStyle: tx(14, c: C.faint), prefixIcon: Icon(icon, color: C.dim))),
    );
  }

  void _pickMall(AppState st) {
    final malls = st.shops.where((s) => s.isMall).toList()..sort((a, b) => a.name.compareTo(b.name));
    showSheet<void>(context, (ctx) {
      Widget row(IconData icon, Color color, String label, VoidCallback onTap) {
        return Pressable(
          onTap: () {
            Hx.light();
            onTap();
            Navigator.of(ctx).pop();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(children: <Widget>[Icon(icon, color: color), const SizedBox(width: 12), Expanded(child: Text(label, style: tx(15)))]),
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('داخل أي مول؟', style: tx(17, w: FontWeight.w700)),
          const SizedBox(height: 6),
          row(Icons.storefront_rounded, C.dim, 'ليس داخل مول (محل مستقل)', () => setState(() => _parent = null)),
          for (final m in malls) row(Icons.local_mall_rounded, C.pink, m.name, () => setState(() => _parent = m)),
          if (malls.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('لا أمولة مسجّلة بعد. أضف المول أولًا ثم محلاته.', style: tx(12.5, c: C.dim))),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    final isMall = _kind == 'mall';
    final parent = isMall ? null : _parent;
    return ScreenFrame(
      st: st,
      title: isMall ? 'مول جديد' : (parent != null ? 'محل داخل ${parent.name}' : 'مكان جديد'),
      child: ListenableBuilder(
        listenable: st.lastFix,
        builder: (context, _) {
          final f = st.lastFix.value;
          final lat = f?.lat ?? parent?.lat;
          final lng = f?.lng ?? parent?.lng;
          final canSave = lat != null && lng != null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: <Widget>[
              GlassBox(
                child: Row(
                  children: <Widget>[
                    Icon(f == null ? Icons.gps_not_fixed_rounded : Icons.gps_fixed_rounded, color: f == null ? C.warn : C.ok),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        f != null
                            ? 'سيُسجَّل المكان في موقعك الحالي (دقة ${f.acc.round()} م)'
                            : (parent != null ? 'لا إشارة GPS: سيأخذ موقع المول' : 'ننتظر إشارة GPS… قف أمام المحل'),
                        style: tx(13.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('نوع المكان', style: tx(12.5, c: C.dim, w: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                runSpacing: 8,
                children: <Widget>[
                  for (final k in kKinds)
                    if (!(k.id == 'mall' && widget.parent != null))
                      KindChip(label: k.short, icon: k.icon, color: k.color, on: _kind == k.id, onTap: () => setState(() => _kind = k.id)),
                ],
              ),
              if (!isMall) ...<Widget>[
                const SizedBox(height: 14),
                Pressable(
                  onTap: widget.parent != null ? null : () => _pickMall(st),
                  child: GlassBox(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.local_mall_rounded, color: parent == null ? C.dim : C.pink),
                        const SizedBox(width: 12),
                        Expanded(child: Text(parent == null ? 'داخل مول؟ (اختياري)' : 'داخل ${parent.name}', style: tx(14.5, c: parent == null ? C.dim : C.text))),
                        if (widget.parent == null) const Icon(Icons.expand_more_rounded, color: C.dim),
                      ],
                    ),
                  ),
                ),
                if (parent != null) ...<Widget>[
                  const SizedBox(height: 10),
                  _field(_unit, 'الطابق / رقم المحل (مثال: الطابق 1 · محل 12)', Icons.stairs_rounded),
                ],
              ],
              const SizedBox(height: 14),
              _field(_name, isMall ? 'اسم المول' : 'اسم المحل', kindOf(_kind).icon),
              _field(_owner, isMall ? 'اسم المسؤول / الإدارة' : 'اسم صاحب المحل', Icons.person_rounded),
              _field(_phone, 'الهاتف', Icons.phone_rounded, type: TextInputType.phone),
              _field(_addr, 'العنوان / وصف', Icons.place_rounded),
              const SizedBox(height: 8),
              BigButton(
                icon: Icons.check_rounded,
                label: isMall ? 'حفظ المول' : 'حفظ المحل',
                onTap: !canSave
                    ? null
                    : () {
                        final la = lat, ln = lng;
                        if (la == null || ln == null) return;
                        if (_name.text.trim().isEmpty) {
                          toast(context, 'اكتب الاسم', bad: true);
                          return;
                        }
                        st.addShop(
                          name: _name.text.trim(),
                          owner: _owner.text.trim(),
                          phone: _phone.text.trim(),
                          address: _addr.text.trim(),
                          lat: la,
                          lng: ln,
                          kind: _kind,
                          parentId: parent?.id ?? '',
                          unit: parent == null ? '' : _unit.text.trim(),
                        );
                        Hx.heartbeat();
                        Navigator.of(context).pop();
                      },
              ),
            ],
          );
        },
      ),
    );
  }
}
