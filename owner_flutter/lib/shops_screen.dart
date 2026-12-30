import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'club_screen.dart' show ShopClubSection;
import 'ctx.dart';
import 'haptics.dart';
import 'home.dart';
import 'kinds.dart';
import 'launch.dart';
import 'map_screen.dart';
import 'omodels.dart';
import 'ops_ui.dart';
import 'photo.dart';
import 'photo_pick.dart';
import 'qr_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

// ───────────────────────── بطاقة محل ─────────────────────────
class ShopTile extends StatelessWidget {
  const ShopTile({super.key, required this.shop, required this.st, this.showParent = false});
  final OShop shop;
  final AppState st;
  final bool showParent;

  @override
  Widget build(BuildContext context) {
    final k = kindOf(shop.kind);
    final stores = shop.isMall ? st.storesOf(shop.id).length : 0;
    final bal = shop.isMall ? st.mallBalance(shop.id) : st.balanceOf(shop.id);
    final sub = <String>[
      k.short,
      if (shop.commune.isNotEmpty) st.communes.nameOf(shop.commune),
      if (shop.workerId.isNotEmpty && st.workerById(shop.workerId) != null) st.workerById(shop.workerId)!.name,
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () {
          Hx.light();
          pushScreen(context, ShopScreen(id: shop.id));
        },
        child: GlassBox(
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: <Widget>[
              PhotoThumb(path: shop.photo, icon: k.icon, color: k.color, size: 48, radius: 15),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(showParent ? st.placeName(shop) : shop.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  if (shop.isMall) Tag('$stores محل', color: k.color, icon: Icons.storefront_rounded),
                  if (!st.balancesMissing && bal > 0.5) ...<Widget>[if (shop.isMall) const SizedBox(height: 4), Text(money(bal), style: tx(14, w: FontWeight.w700, c: C.warn))],
                  if (!shop.hasLocation) const Icon(Icons.location_off_rounded, size: 16, color: C.faint),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── قائمة العملاء ─────────────────────────
class ShopsTab extends StatefulWidget {
  const ShopsTab({super.key});
  @override
  State<ShopsTab> createState() => _ShopsTabState();
}

class _ShopsTabState extends State<ShopsTab> {
  final TextEditingController _q = TextEditingController();
  String _kind = '';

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
        final filtering = q.isNotEmpty || _kind.isNotEmpty;
        final list = st.shops.where((s) {
          if (!filtering && s.inMall) return false; // محلات المول تظهر داخل المول
          if (_kind.isNotEmpty && s.kind != _kind) return false;
          if (q.isEmpty) return true;
          return '${s.name} ${s.owner} ${s.phone} ${s.address} ${st.communes.nameOf(s.commune)}'.toLowerCase().contains(q);
        }).toList();
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 10, 0),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text('العملاء', style: tx(22, w: FontWeight.w700))),
                  topIcon(Icons.add_business_rounded, () => pushScreen(context, const ShopFormScreen())),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: TextField(
                controller: _q,
                onChanged: (_) => setState(() {}),
                style: tx(14.5),
                decoration: InputDecoration(hintText: 'ابحث بالاسم أو الهاتف أو البلدية', hintStyle: tx(13.5, c: C.faint), prefixIcon: const Icon(Icons.search_rounded, color: C.dim), isDense: true),
              ),
            ),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: <Widget>[
                  Chip2(label: 'الكل (${st.shops.length})', on: _kind.isEmpty, onTap: () => setState(() => _kind = '')),
                  for (final k in kKinds)
                    if (st.shops.any((s) => s.kind == k.id)) Chip2(label: k.short, icon: k.icon, color: k.color, on: _kind == k.id, onTap: () => setState(() => _kind = _kind == k.id ? '' : k.id)),
                ],
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? EmptyState(
                      icon: Icons.storefront_rounded,
                      title: st.shops.isEmpty ? 'لا يوجد عملاء بعد' : 'لا نتائج',
                      hint: st.shops.isEmpty ? 'أضف محلًا أو سوبرماركت أو مولًا بصورته وموقعه.' : '',
                      action: st.shops.isEmpty ? SizedBox(width: 220, child: BigButton(icon: Icons.add_business_rounded, label: 'إضافة عميل', height: 50, onTap: () => pushScreen(context, const ShopFormScreen()))) : null,
                    )
                  : RefreshIndicator(
                      color: C.glow,
                      backgroundColor: C.surface2,
                      onRefresh: () => st.sync(),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                        children: <Widget>[for (final s in list) ShopTile(shop: s, st: st, showParent: filtering)],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── صفحة محل / مول ─────────────────────────
class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key, required this.id});
  final String id;

  Future<void> _delete(BuildContext context, AppState st, OShop s) async {
    if (s.isMall && st.storesOf(s.id).isNotEmpty) {
      toast(context, 'احذف محلات المول أو انقلها أولًا', bad: true);
      return;
    }
    final ok = await confirmBox(context, 'حذف ${s.name}؟', 'يُخفى من القوائم والخريطة. مبيعاته السابقة تبقى محفوظة.', ok: 'حذف', danger: true);
    if (!ok || !context.mounted) return;
    try {
      await st.deleteShop(s.id);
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
        final s = st.shopById(id);
        if (s == null) {
          return ScreenFrame(st: st, title: 'عميل', child: const EmptyState(icon: Icons.store_mall_directory_rounded, title: 'لم يعد هذا المكان موجودًا'));
        }
        final k = kindOf(s.kind);
        final mall = s.inMall ? st.shopById(s.parentId) : null;
        final stores = s.isMall ? st.storesOf(s.id) : <OShop>[];
        final bal = s.isMall ? st.mallBalance(s.id) : st.balanceOf(s.id);
        final w = s.workerId.isEmpty ? null : st.workerById(s.workerId);
        final shopOps = st.ops.where((o) => o.shopId == s.id).take(6).toList();
        return ScreenFrame(
          st: st,
          title: s.name,
          actions: <Widget>[topIcon(Icons.edit_rounded, () => pushScreen(context, ShopFormScreen(shop: s)))],
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              Center(child: PhotoThumb(path: s.photo, icon: k.icon, color: k.color, size: 120, radius: 34, viewer: true, title: s.name)),
              const SizedBox(height: 12),
              Center(child: Text(s.name, textAlign: TextAlign.center, style: tx(21, w: FontWeight.w700))),
              const SizedBox(height: 6),
              Center(
                child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: <Widget>[
                  Tag(k.label, color: k.color, icon: k.icon),
                  if (s.commune.isNotEmpty) Tag(st.communes.nameOf(s.commune), color: st.communes.byIdOrNull(s.commune)?.color ?? C.violetL, icon: Icons.place_rounded),
                  if (s.unit.isNotEmpty) Tag(s.unit, color: C.dim, icon: Icons.tag_rounded),
                  if (s.pending) const Tag('بانتظار الموافقة (سجّل نفسه)', color: C.pink, icon: Icons.fiber_new_rounded),
                ]),
              ),
              if (s.owner.isNotEmpty || s.address.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Center(child: Text(<String>[if (s.owner.isNotEmpty) s.owner, if (s.address.isNotEmpty) s.address].join(' • '), textAlign: TextAlign.center, style: tx(12.5, c: C.dim))),
              ],
              const SizedBox(height: 14),
              Row(children: <Widget>[
                Kpi(icon: Icons.account_balance_wallet_rounded, value: st.balancesMissing ? '—' : money(bal), caption: s.isMall ? 'ديون المول ومحلاته' : 'الدين', color: bal > 0.5 ? C.warn : C.ok),
                if (s.isMall) ...<Widget>[const SizedBox(width: 10), Kpi(icon: Icons.storefront_rounded, value: '${stores.length}', caption: 'محلات داخله', color: k.color)],
              ]),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Expanded(child: _btn(Icons.call_rounded, 'اتصال', s.phone.isEmpty ? null : () => callPhone(s.phone))),
                const SizedBox(width: 8),
                Expanded(child: _btn(Icons.chat_rounded, 'واتساب', s.phone.isEmpty ? null : () => openWhatsapp(s.phone, ''))),
                const SizedBox(width: 8),
                Expanded(child: _btn(Icons.map_rounded, 'الخريطة', s.hasLocation ? () => pushScreen(context, MapScreen(focusShop: s.id)) : null)),
              ]),
              const SizedBox(height: 8),
              Row(children: <Widget>[
                Expanded(child: _btn(Icons.qr_code_2_rounded, 'رمز QR للطلب عن بُعد', () => pushScreen(context, ShopQrScreen(shopId: s.id)))),
              ]),
              if (!s.isMall) ShopClubSection(key: ValueKey<String>('club-${s.id}'), shop: s, st: st),
              if (mall != null) ...<Widget>[
                const SectionTitle('داخل مول'),
                ShopTile(shop: mall, st: st),
              ],
              if (w != null) ...<Widget>[
                const SectionTitle('العامل المسؤول'),
                Row(children: <Widget>[
                  PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 40, radius: 13),
                  const SizedBox(width: 10),
                  Text(w.name, style: tx(14.5, w: FontWeight.w600)),
                ]),
              ],
              if (s.isMall) ...<Widget>[
                SectionTitle('محلات المول (${stores.length})', trailing: GestureDetector(onTap: () => pushScreen(context, ShopFormScreen(parentId: s.id)), child: Row(children: <Widget>[const Icon(Icons.add_rounded, size: 18, color: C.violetL), Text('إضافة محل', style: tx(12.5, c: C.violetL))]))),
                if (stores.isEmpty) Padding(padding: const EdgeInsets.all(10), child: Text('لا توجد محلات داخل هذا المول بعد.', textAlign: TextAlign.center, style: tx(13, c: C.dim))),
                for (final c in stores) ShopTile(shop: c, st: st),
              ],
              if (s.notes.isNotEmpty) ...<Widget>[
                const SectionTitle('ملاحظات'),
                Text(s.notes, style: tx(13.5, c: C.dim, h: 1.6)),
              ],
              if (shopOps.isNotEmpty) ...<Widget>[
                const SectionTitle('آخر عملياته'),
                for (final o in shopOps) OpTile(op: o, st: st),
              ],
              const SizedBox(height: 18),
              Pressable(onTap: () => _delete(context, st, s), child: Center(child: Text('حذف', style: tx(13.5, c: C.bad)))),
            ],
          ),
        );
      },
    );
  }

  Widget _btn(IconData icon, String label, VoidCallback? onTap) {
    return Pressable(
      onTap: onTap == null
          ? null
          : () {
              Hx.tap();
              onTap();
            },
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[Icon(icon, size: 18, color: C.violetL), const SizedBox(width: 6), Text(label, style: tx(12.5))]),
        ),
      ),
    );
  }
}

// ───────────────────────── نموذج محل / مول ─────────────────────────
class ShopFormScreen extends StatefulWidget {
  const ShopFormScreen({super.key, this.shop, this.parentId = ''});
  final OShop? shop;
  final String parentId;
  @override
  State<ShopFormScreen> createState() => _ShopFormScreenState();
}

class _ShopFormScreenState extends State<ShopFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _owner;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  late final TextEditingController _unit;
  late final TextEditingController _opening;
  late final TextEditingController _rc;
  late final TextEditingController _nif;
  late final TextEditingController _nis;
  late final TextEditingController _ai;
  late final PhotoDraft _photo;
  late String _kind;
  late String _parent;
  late String _commune;
  late String _worker;
  double _lat = 0;
  double _lng = 0;
  bool _communeManual = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final s = widget.shop;
    _name = TextEditingController(text: s?.name ?? '');
    _owner = TextEditingController(text: s?.owner ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _address = TextEditingController(text: s?.address ?? '');
    _notes = TextEditingController(text: s?.notes ?? '');
    _unit = TextEditingController(text: s?.unit ?? '');
    _opening = TextEditingController(text: (s != null && s.opening != 0) ? qtyStr(s.opening) : '');
    _rc = TextEditingController(text: s?.rc ?? '');
    _nif = TextEditingController(text: s?.nif ?? '');
    _nis = TextEditingController(text: s?.nis ?? '');
    _ai = TextEditingController(text: s?.ai ?? '');
    _photo = PhotoDraft(s?.photo ?? '');
    _parent = s?.parentId ?? widget.parentId;
    _kind = s?.kind ?? 'shop';
    _commune = s?.commune ?? '';
    _worker = s?.workerId ?? '';
    _lat = s?.lat ?? 0;
    _lng = s?.lng ?? 0;
    _communeManual = _commune.isNotEmpty;
    if (s == null && _parent.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _inheritFromMall());
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_name, _owner, _phone, _address, _notes, _unit, _opening, _rc, _nif, _nis, _ai]) {
      c.dispose();
    }
    super.dispose();
  }

  void _inheritFromMall() {
    if (!mounted) return;
    final st = Ctx.of(context).st;
    final m = st.shopById(_parent);
    if (m == null) return;
    setState(() {
      if (_lat == 0 && _lng == 0 && m.hasLocation) {
        _lat = m.lat;
        _lng = m.lng;
      }
      if (_commune.isEmpty) _commune = m.commune;
      if (_worker.isEmpty) _worker = m.workerId;
    });
  }

  void _setLocation(double lat, double lng) {
    final st = Ctx.of(context).st;
    setState(() {
      _lat = lat;
      _lng = lng;
      if (!_communeManual) {
        final c = st.communes.at(lat, lng);
        if (c != null) _commune = c.id;
      }
    });
  }

  Future<void> _pickOnMap() async {
    final r = await pickLocation(context, lat: _lat == 0 ? null : _lat, lng: _lng == 0 ? null : _lng);
    if (r != null && mounted) _setLocation(r[0], r[1]);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    var t = d?.text ?? '';
    const arDigits = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < 10; i++) {
      t = t.replaceAll(arDigits[i], '$i');
    }
    final m = RegExp(r'(-?\d{1,3}\.\d+)\s*[,،;\s]\s*(-?\d{1,3}\.\d+)').firstMatch(t);
    if (m == null) {
      if (mounted) toast(context, 'انسخ الإحداثيات من خرائط قوقل أولًا (مثل 36.47, 2.83)', bad: true);
      return;
    }
    final a = double.parse(m.group(1)!);
    final b = double.parse(m.group(2)!);
    if (a.abs() > 90 || b.abs() > 180) {
      if (mounted) toast(context, 'إحداثيات غير صحيحة', bad: true);
      return;
    }
    if (mounted) {
      Hx.tap();
      _setLocation(a, b);
    }
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, _kind == 'mall' ? 'اكتب اسم المول' : 'اكتب اسم المحل', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final old = widget.shop;
      final id = old?.id ?? uid('s');
      final path = await commitPhoto(st, _photo, 'shops', id);
      final s = OShop(
        id: id,
        name: name,
        owner: _owner.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        notes: _notes.text.trim(),
        commune: _commune,
        workerId: _worker,
        lat: _lat,
        lng: _lng,
        kind: _kind,
        parentId: _kind == 'mall' ? '' : _parent,
        unit: (_kind == 'mall' || _parent.isEmpty) ? '' : _unit.text.trim(),
        opening: parseNum(_opening.text),
        photo: path,
        rc: _rc.text.trim(),
        nif: _nif.text.trim(),
        nis: _nis.text.trim(),
        ai: _ai.text.trim(),
        raw: old?.raw ?? kNoRaw,
      );
      await st.saveShop(s);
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
    final isNew = widget.shop == null;
    final isMall = _kind == 'mall';
    final k = kindOf(_kind);
    final malls = st.shops.where((s) => s.isMall && s.id != widget.shop?.id).toList();
    final hasLoc = _lat != 0 || _lng != 0;
    return ListenableBuilder(
      listenable: st.communes,
      builder: (context, _) => ScreenFrame(
      st: st,
      title: isNew ? (isMall ? 'مول جديد' : 'عميل جديد') : 'تعديل',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: <Widget>[
          PhotoField(draft: _photo, icon: k.icon, color: k.color, label: isMall ? 'صورة المول' : 'صورة المحل'),
          const SizedBox(height: 18),
          Text('نوع المكان', style: tx(13, c: C.dim)),
          const SizedBox(height: 8),
          Wrap(
            runSpacing: 8,
            children: <Widget>[
              for (final x in kKinds)
                Chip2(
                  label: x.short,
                  icon: x.icon,
                  color: x.color,
                  on: _kind == x.id,
                  onTap: () => setState(() {
                    _kind = x.id;
                    if (x.id == 'mall') _parent = '';
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Field(ctl: _name, label: isMall ? 'اسم المول' : 'اسم المحل', icon: k.icon),
          if (!isMall && malls.isNotEmpty) ...<Widget>[
            Text('هل المحل داخل مول؟', style: tx(13, c: C.dim)),
            const SizedBox(height: 8),
            Wrap(
              runSpacing: 8,
              children: <Widget>[
                Chip2(label: 'لا', on: _parent.isEmpty, onTap: () => setState(() => _parent = '')),
                for (final m in malls)
                  Chip2(
                    label: m.name,
                    icon: Icons.local_mall_rounded,
                    color: kindOf('mall').color,
                    on: _parent == m.id,
                    onTap: () {
                      setState(() => _parent = m.id);
                      _inheritFromMall();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_parent.isNotEmpty) Field(ctl: _unit, label: 'الطابق / رقم المحل داخل المول', icon: Icons.tag_rounded),
          ],
          Field(ctl: _owner, label: 'اسم صاحب المحل', icon: Icons.person_rounded),
          Field(ctl: _phone, label: 'الهاتف', icon: Icons.call_rounded, phone: true, ltr: true),
          Field(ctl: _address, label: 'العنوان', icon: Icons.signpost_rounded),
          GlassBox(
            radius: 20,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  Icon(hasLoc ? Icons.location_on_rounded : Icons.location_off_rounded, color: hasLoc ? C.ok : C.warn, size: 22),
                  const SizedBox(width: 8),
                  Expanded(child: Text(hasLoc ? '${_lat.toStringAsFixed(5)} ، ${_lng.toStringAsFixed(5)}' : 'لم يُحدَّد الموقع بعد', style: tx(13.5, w: FontWeight.w600))),
                ]),
                const SizedBox(height: 10),
                Row(children: <Widget>[
                  Expanded(child: _locBtn(Icons.touch_app_rounded, 'من الخريطة', _pickOnMap)),
                  const SizedBox(width: 8),
                  Expanded(child: _locBtn(Icons.content_paste_rounded, 'لصق إحداثيات', _paste)),
                ]),
              ],
            ),
          ),
          const SectionTitle('البلدية'),
          if (st.communes.list.isEmpty)
            Text(st.communes.status == 'loading' ? 'جارٍ تحميل البلديات…' : 'تعذّر تحميل حدود البلديات (تحتاج إنترنت مرة واحدة).', style: tx(12.5, c: C.dim))
          else
            Wrap(
              spacing: 0,
              runSpacing: 8,
              children: <Widget>[
                for (final c in st.communes.list)
                  Chip2(
                    label: c.ar,
                    color: c.color,
                    on: _commune == c.id,
                    onTap: () => setState(() {
                      _commune = _commune == c.id ? '' : c.id;
                      _communeManual = _commune.isNotEmpty;
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Text('تُحدَّد تلقائيًا من الموقع. العامل يرى محلات بلدياته.', style: tx(11.5, c: C.faint)),
          const SectionTitle('العامل المسؤول (اختياري)'),
          if (st.workers.isEmpty)
            Text('لا يوجد عمال بعد.', style: tx(12.5, c: C.dim))
          else
            Wrap(
              runSpacing: 8,
              children: <Widget>[
                Chip2(label: 'بدون', on: _worker.isEmpty, onTap: () => setState(() => _worker = '')),
                for (final w in st.workers) Chip2(label: w.name, color: w.col, on: _worker == w.id, onTap: () => setState(() => _worker = w.id)),
              ],
            ),
          const SizedBox(height: 14),
          const SectionTitle('بيانات جبائية للفاتورة (اختياري، للعملاء من الشركات)'),
          Row(children: <Widget>[
            Expanded(child: Field(ctl: _rc, label: 'السجل التجاري RC', icon: Icons.badge_rounded, ltr: true)),
            const SizedBox(width: 10),
            Expanded(child: Field(ctl: _nif, label: 'الرقم الجبائي NIF', icon: Icons.numbers_rounded, ltr: true)),
          ]),
          Row(children: <Widget>[
            Expanded(child: Field(ctl: _nis, label: 'الإحصائي NIS', icon: Icons.pin_rounded, ltr: true)),
            const SizedBox(width: 10),
            Expanded(child: Field(ctl: _ai, label: 'مادة الضريبة AI', icon: Icons.receipt_rounded, ltr: true)),
          ]),
          Field(ctl: _opening, label: 'دين سابق على الزبون (اختياري)', icon: Icons.account_balance_wallet_rounded, number: true, ltr: true),
          Field(ctl: _notes, label: 'ملاحظات', icon: Icons.notes_rounded, lines: 3),
          const SizedBox(height: 12),
          BigButton(icon: Icons.check_rounded, label: isNew ? 'إضافة' : 'حفظ', busy: _busy, onTap: _save),
        ],
      ),
    ),
    );
  }

  Widget _locBtn(IconData icon, String label, VoidCallback onTap) {
    return Pressable(
      onTap: () {
        Hx.tap();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[Icon(icon, size: 18, color: C.violetL), const SizedBox(width: 6), Text(label, style: tx(12.5))]),
      ),
    );
  }
}
