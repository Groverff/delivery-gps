import 'package:flutter/material.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'io.dart';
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
  bool _byOrder = true;

  List<Shop> _sorted(AppState st) {
    final q = _q.trim();
    var list = st.shops.where((s) => q.isEmpty || s.name.contains(q) || s.owner.contains(q) || s.phone.contains(q) || s.address.contains(q)).toList();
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
                      decoration: InputDecoration(hintText: 'ابحث عن محل…', hintStyle: tx(14, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim)),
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
                  ? Center(child: Text('لا محلات', style: tx(14, c: C.dim)))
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

class _ShopTile extends StatelessWidget {
  const _ShopTile({required this.shop, required this.st, required this.fix, this.index});
  final Shop shop;
  final AppState st;
  final Fix? fix;
  final int? index;

  @override
  Widget build(BuildContext context) {
    final bal = st.balanceOf(shop.id);
    final d = (fix != null && shop.hasLocation) ? hav(fix!.lat, fix!.lng, shop.lat, shop.lng) : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey<String>('shop-${shop.id}'),
        direction: DismissDirection.horizontal,
        background: _swipeBg(Icons.shopping_cart_rounded, C.violet, AlignmentDirectional.centerStart),
        secondaryBackground: _swipeBg(Icons.navigation_rounded, C.ok, AlignmentDirectional.centerEnd),
        confirmDismiss: (dir) async {
          Hx.light();
          if (dir == DismissDirection.startToEnd) {
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellScreen(shop: shop)));
          } else {
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapScreen(destination: shop)));
          }
          return false;
        },
        child: Pressable(
          onTap: () => showShopSheet(context, shop),
          onLongPress: () {
            Hx.light();
            _quickPreview(context, st, shop);
          },
          child: GlassBox(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            radius: 20,
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.violet.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: index != null ? Text('$index', style: tx(15, w: FontWeight.w700, c: C.glow)) : const Icon(Icons.storefront_rounded, color: C.violetL),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(shop.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(15, w: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(shop.owner.isNotEmpty ? shop.owner : shop.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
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
  showSheet<void>(context, (ctx) {
    final bal = st.balanceOf(shop.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(children: <Widget>[const Icon(Icons.visibility_rounded, color: C.glow, size: 18), const SizedBox(width: 8), Text('معاينة سريعة', style: tx(12.5, c: C.dim))]),
        const SizedBox(height: 8),
        Text(shop.name, style: tx(19, w: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
          Tag(bal > 0 ? 'عليه ${money(bal)} ${st.currency}' : 'لا دين', color: bal > 0 ? C.warn : C.ok, icon: Icons.account_balance_wallet_outlined),
          if (shop.phone.isNotEmpty) Tag(shop.phone, icon: Icons.phone_rounded),
        ]),
        const SizedBox(height: 12),
        if (last.isEmpty)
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
    final bal = st.balanceOf(shop.id);
    final last = st.sales.where((s) => s.shopId == shop.id).take(3).toList();
    void push(Widget w) {
      Navigator.of(ctx).pop();
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(shop.name, style: tx(20, w: FontWeight.w700)),
        const SizedBox(height: 4),
        if (shop.owner.isNotEmpty || shop.address.isNotEmpty) Text(<String>[if (shop.owner.isNotEmpty) shop.owner, if (shop.address.isNotEmpty) shop.address].join(' • '), style: tx(12.5, c: C.dim)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: <Widget>[
          Tag(bal > 0 ? 'عليه ${money(bal)} ${st.currency}' : (bal < 0 ? 'له ${money(-bal)} ${st.currency}' : 'لا دين'), color: bal > 0 ? C.warn : C.ok, icon: Icons.account_balance_wallet_outlined),
          if (shop.phone.isNotEmpty) Tag(shop.phone, icon: Icons.phone_rounded),
        ]),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[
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

// ───────────────────────── إضافة محل ─────────────────────────
class AddShopScreen extends StatefulWidget {
  const AddShopScreen({super.key});
  @override
  State<AddShopScreen> createState() => _AddShopScreenState();
}

class _AddShopScreenState extends State<AddShopScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _owner = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _addr = TextEditingController();

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  Widget _field(TextEditingController c, String hint, IconData icon, {TextInputType? type}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(controller: c, keyboardType: type, style: tx(14.5), decoration: InputDecoration(hintText: hint, hintStyle: tx(14, c: C.faint), prefixIcon: Icon(icon, color: C.dim))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    return ScreenFrame(
      st: st,
      title: 'محل جديد',
      child: ListenableBuilder(
        listenable: st.lastFix,
        builder: (context, _) {
          final f = st.lastFix.value;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: <Widget>[
              GlassBox(
                child: Row(
                  children: <Widget>[
                    Icon(f == null ? Icons.gps_not_fixed_rounded : Icons.gps_fixed_rounded, color: f == null ? C.warn : C.ok),
                    const SizedBox(width: 10),
                    Expanded(child: Text(f == null ? 'ننتظر إشارة GPS… قف أمام المحل' : 'سيُسجَّل المحل في موقعك الحالي (دقة ${f.acc.round()} م)', style: tx(13.5))),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _field(_name, 'اسم المحل', Icons.storefront_rounded),
              _field(_owner, 'اسم صاحب المحل', Icons.person_rounded),
              _field(_phone, 'الهاتف', Icons.phone_rounded, type: TextInputType.phone),
              _field(_addr, 'العنوان / وصف', Icons.place_rounded),
              const SizedBox(height: 8),
              BigButton(
                icon: Icons.check_rounded,
                label: 'حفظ المحل',
                onTap: f == null
                    ? null
                    : () {
                        if (_name.text.trim().isEmpty) {
                          toast(context, 'اكتب اسم المحل', bad: true);
                          return;
                        }
                        st.addShop(name: _name.text.trim(), owner: _owner.text.trim(), phone: _phone.text.trim(), address: _addr.text.trim(), lat: f.lat, lng: f.lng);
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
