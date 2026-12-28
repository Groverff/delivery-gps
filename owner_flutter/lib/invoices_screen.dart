import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'home.dart';
import 'invoice_render.dart';
import 'omodels.dart';
import 'ops_ui.dart';
import 'pdf_lite.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

String _invDate(int ts) {
  final p = dayKeyOf(ts).split('-');
  return '${p[2]}/${p[1]}/${p[0]}';
}

Color _invColor(OInvoice i) => i.isVoid ? C.faint : (i.isPaid ? C.ok : (i.overdue ? C.bad : C.warn));
String _invLabel(OInvoice i) => i.isVoid ? 'ملغاة' : (i.isPaid ? 'مدفوعة' : (i.overdue ? 'متأخرة' : 'غير مدفوعة'));

// ───────────────────────── قائمة الفواتير ─────────────────────────
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  String _filter = 'all';
  bool _loading = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final st = Ctx.read(context);
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await st.loadInvoices();
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final all = st.invoices;
        final list = all.where((i) {
          if (_filter == 'unpaid') return i.status == 'unpaid';
          if (_filter == 'paid') return i.isPaid;
          if (_filter == 'void') return i.isVoid;
          return true;
        }).toList();
        var due = 0.0;
        var n = 0;
        for (final i in all) {
          if (i.status == 'unpaid') {
            due += i.ttc;
            n++;
          }
        }
        return ScreenFrame(
          st: st,
          title: 'الفواتير',
          actions: <Widget>[topIcon(Icons.refresh_rounded, _load)],
          child: Column(
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  children: <Widget>[
                    if (_err != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Text(_err!, style: tx(12.5, h: 1.45))),
                      ),
                    GlassBox(
                      tint: C.violet,
                      radius: 22,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.pending_actions_rounded, color: C.warn),
                          const SizedBox(width: 10),
                          Expanded(child: Text('غير مدفوعة ($n)', style: tx(13.5, c: C.dim))),
                          Text(moneyOf(st, due), style: tx(18, w: FontWeight.w800)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        Chip2(label: 'الكل', on: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                        Chip2(label: 'غير مدفوعة', on: _filter == 'unpaid', onTap: () => setState(() => _filter = 'unpaid')),
                        Chip2(label: 'مدفوعة', on: _filter == 'paid', onTap: () => setState(() => _filter = 'paid')),
                        Chip2(label: 'ملغاة', on: _filter == 'void', onTap: () => setState(() => _filter = 'void')),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_loading && all.isEmpty)
                      const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                    else if (list.isEmpty)
                      const EmptyState(icon: Icons.receipt_long_rounded, title: 'لا توجد فواتير هنا', hint: 'اضغط «فاتورة جديدة» لتحويل وصولات عميل إلى فاتورة رسمية.')
                    else
                      for (final i in list) _InvTile(inv: i, st: st),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: BigButton(icon: Icons.add_rounded, label: 'فاتورة جديدة', onTap: () => pushScreen(context, const NewInvoiceScreen())),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InvTile extends StatelessWidget {
  const _InvTile({required this.inv, required this.st});
  final OInvoice inv;
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final shop = st.shopById(inv.shopId);
    final bn = toS(inv.buyer['name']);
    final name = bn.isNotEmpty ? bn : (shop == null ? 'عميل' : st.placeName(shop));
    final color = _invColor(inv);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () {
          Hx.light();
          pushScreen(context, InvoiceViewScreen(id: inv.id));
        },
        child: GlassBox(
          radius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.receipt_long_rounded, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(15, w: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Directionality(textDirection: TextDirection.ltr, child: Text('${inv.no}  •  ${_invDate(inv.ts)}', style: tx(11.5, c: C.dim))),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(moneyOf(st, inv.ttc), style: tx(15.5, w: FontWeight.w700)),
                  const SizedBox(height: 4),
                  StatusPill(color: color, text: _invLabel(inv)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── فاتورة جديدة ─────────────────────────
class NewInvoiceScreen extends StatefulWidget {
  const NewInvoiceScreen({super.key, this.shopId = ''});
  final String shopId;
  @override
  State<NewInvoiceScreen> createState() => _NewInvoiceScreenState();
}

class _NewInvoiceScreenState extends State<NewInvoiceScreen> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _note = TextEditingController();
  OShop? _shop;
  List<OSale> _sales = <OSale>[];
  final Set<String> _sel = <String>{};
  bool _loading = false;
  bool _busy = false;
  int _due = 0;

  @override
  void initState() {
    super.initState();
    if (widget.shopId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = Ctx.read(context).shopById(widget.shopId);
        if (s != null) _pick(s);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(OShop s) async {
    final st = Ctx.read(context);
    setState(() {
      _shop = s;
      _loading = true;
      _sales = <OSale>[];
      _sel.clear();
    });
    try {
      final list = await st.unbilledSales(s.id);
      if (!mounted) return;
      setState(() {
        _sales = list;
        _sel.addAll(list.map((e) => e.id));
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _selTotal {
    var t = 0.0;
    for (final s in _sales) {
      if (_sel.contains(s.id)) t += s.total;
    }
    return t;
  }

  Future<void> _issue() async {
    final st = Ctx.of(context).st;
    final shop = _shop;
    if (shop == null || _sel.isEmpty) return;
    setState(() => _busy = true);
    try {
      final inv = await st.createInvoice(shop.id, _sel.toList(), dueDays: _due, note: _note.text.trim());
      Hx.heartbeat();
      if (!mounted) return;
      if (inv == null) {
        Navigator.of(context).pop();
        return;
      }
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => InvoiceViewScreen(id: inv.id)));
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
    final shop = _shop;
    return ScreenFrame(
      st: st,
      title: 'فاتورة جديدة',
      child: shop == null ? _pickClient(st) : _pickSales(st, shop),
    );
  }

  Widget _pickClient(AppState st) {
    final q = _search.text.trim();
    final list = st.shops.where((s) => !s.isMall && (q.isEmpty || s.name.contains(q) || s.owner.contains(q))).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: <Widget>[
        Field(ctl: _search, label: 'ابحث عن العميل', icon: Icons.search_rounded, onChanged: (_) => setState(() {})),
        if (list.isEmpty)
          const EmptyState(icon: Icons.storefront_rounded, title: 'لا يوجد عملاء مطابقون')
        else
          for (final s in list.take(60))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: () {
                  Hx.light();
                  _pick(s);
                },
                child: GlassBox(
                  radius: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.storefront_rounded, color: C.violetL),
                      const SizedBox(width: 10),
                      Expanded(child: Text(st.placeName(s), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w600))),
                      if (s.hasFiscal) const Tag('بيانات جبائية', color: C.ok),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _pickSales(AppState st, OShop shop) {
    final biz = st.settings['business'] is Map ? Map<String, dynamic>.from(st.settings['business'] as Map) : <String, dynamic>{};
    final needBiz = toS(biz['name']).isEmpty || (toS(biz['nif']).isEmpty && toS(biz['rc']).isEmpty);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: <Widget>[
        GlassBox(
          tint: C.violet,
          radius: 20,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: <Widget>[
              const Icon(Icons.storefront_rounded, color: C.violetL),
              const SizedBox(width: 10),
              Expanded(child: Text(st.placeName(shop), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(15.5, w: FontWeight.w700))),
              TextButton(onPressed: _busy ? null : () => setState(() => _shop = null), child: Text('تغيير', style: tx(13, c: C.violetL))),
            ],
          ),
        ),
        if (needBiz)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Text('بيانات شركتك (الاسم وNIF أو RC) ناقصة. أكملها من الإعدادات قبل الإصدار لأنها تُثبَّت في الفاتورة.', style: tx(12.5, h: 1.45))),
          ),
        if (!shop.hasFiscal)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Text('لم تُدخل البيانات الجبائية لهذا العميل (RC/NIF…). أضفها من صفحة العميل إن كان شركة.', style: tx(12.5, h: 1.45))),
          ),
        SectionTitle(
          'الوصولات غير المفوترة (${_sales.length})',
          trailing: _sales.isEmpty
              ? null
              : GestureDetector(
                  onTap: () => setState(() {
                    if (_sel.length == _sales.length) {
                      _sel.clear();
                    } else {
                      _sel.addAll(_sales.map((e) => e.id));
                    }
                  }),
                  child: Text(_sel.length == _sales.length ? 'إلغاء التحديد' : 'تحديد الكل', style: tx(12.5, c: C.violetL)),
                ),
        ),
        if (_loading)
          const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
        else if (_sales.isEmpty)
          const EmptyState(icon: Icons.task_alt_rounded, title: 'لا توجد وصولات غير مفوترة', hint: 'كل وصولات هذا العميل فُوتِرت، أو لم يُسجَّل له بيع بعد.')
        else
          for (final s in _sales)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: () => setState(() {
                  if (!_sel.add(s.id)) _sel.remove(s.id);
                }),
                child: GlassBox(
                  radius: 18,
                  tint: _sel.contains(s.id) ? C.violet : null,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: <Widget>[
                      Icon(_sel.contains(s.id) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: _sel.contains(s.id) ? C.violetL : C.faint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Directionality(textDirection: TextDirection.ltr, child: Text(s.receiptNo.isEmpty ? 'وصل' : s.receiptNo, style: tx(13.5, w: FontWeight.w600))),
                            Text('${opWhen(s.ts)}  •  ${s.lines.length} صنف', style: tx(11.5, c: C.dim)),
                          ],
                        ),
                      ),
                      Text(moneyOf(st, s.total), style: tx(14.5, w: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
        if (_sales.isNotEmpty) ...<Widget>[
          const SectionTitle('أجل الدفع'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final d in const <int>[0, 15, 30, 60]) Chip2(label: d == 0 ? 'عند الاستلام' : '$d يومًا', on: _due == d, onTap: () => setState(() => _due = d)),
            ],
          ),
          const SizedBox(height: 12),
          Field(ctl: _note, label: 'ملاحظة على الفاتورة (اختياري)', icon: Icons.notes_rounded, lines: 2),
          GlassBox(
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                Expanded(child: Text('المحدد: ${_sel.length} وصل', style: tx(13.5, c: C.dim))),
                Text('${moneyOf(st, _selTotal)}  TTC', style: tx(16.5, w: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BigButton(icon: Icons.receipt_long_rounded, label: 'إصدار الفاتورة', busy: _busy, onTap: _sel.isEmpty ? null : _issue),
        ],
      ],
    );
  }
}

// ───────────────────────── عرض الفاتورة ومشاركتها ─────────────────────────
class InvoiceViewScreen extends StatefulWidget {
  const InvoiceViewScreen({super.key, required this.id});
  final String id;
  @override
  State<InvoiceViewScreen> createState() => _InvoiceViewScreenState();
}

class _InvoiceViewScreenState extends State<InvoiceViewScreen> {
  List<Uint8List> _pages = <Uint8List>[];
  String _shownStatus = '';
  bool _rendering = false;
  bool _busy = false;
  String? _err;

  OInvoice? _inv(AppState st) {
    for (final i in st.invoices) {
      if (i.id == widget.id) return i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _render());
  }

  Future<void> _render() async {
    final inv = _inv(Ctx.read(context));
    if (inv == null) return;
    setState(() {
      _rendering = true;
      _err = null;
    });
    try {
      final p = await invoicePngs(inv);
      if (!mounted) return;
      setState(() {
        _pages = p;
        _shownStatus = inv.status;
      });
    } catch (_) {
      if (mounted) setState(() => _err = 'تعذّر رسم الفاتورة. حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  Future<void> _sharePdf(OInvoice inv, AppState st) async {
    setState(() => _busy = true);
    try {
      final pdf = await invoicePdf(inv);
      await shareBytes(pdf, '${inv.no}.pdf', text: 'فاتورة ${inv.no} — ${moneyOf(st, inv.ttc)}');
    } catch (e) {
      if (mounted) toast(context, 'تعذّر إنشاء الملف: ${errText(e)}', bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareImage(OInvoice inv) async {
    if (_pages.isEmpty) return;
    setState(() => _busy = true);
    try {
      await shareBytes(_pages.first, '${inv.no}.png', text: 'فاتورة ${inv.no}');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePaid(OInvoice inv, AppState st) async {
    setState(() => _busy = true);
    try {
      await st.setInvoicePaid(inv, !inv.isPaid);
      Hx.heartbeat();
      await _render();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _void(OInvoice inv, AppState st) async {
    final ok = await confirmBox(context, 'إلغاء الفاتورة ${inv.no}؟', 'يبقى رقمها محجوزًا ولا يُعاد استعماله، وتتحرر وصولاتها لتُفوتَر من جديد. لا يتغير أي مبلغ في حساب العميل.', ok: 'إلغاء الفاتورة', danger: true);
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await st.voidInvoice(inv);
      Hx.heartbeat();
      await _render();
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final inv = _inv(st);
        if (inv == null) {
          return ScreenFrame(st: st, title: 'الفاتورة', child: const EmptyState(icon: Icons.receipt_long_rounded, title: 'لم أجد هذه الفاتورة'));
        }
        return ScreenFrame(
          st: st,
          title: inv.no,
          child: Column(
            children: <Widget>[
              Expanded(
                child: _rendering && _pages.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : (_err != null && _pages.isEmpty)
                        ? EmptyState(icon: Icons.error_outline_rounded, title: _err!, action: SizedBox(width: 180, child: BigButton(icon: Icons.refresh_rounded, label: 'إعادة', height: 48, onTap: _render)))
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                            children: <Widget>[
                              if (_shownStatus.isNotEmpty && _shownStatus != inv.status)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text('جارٍ تحديث المعاينة…', textAlign: TextAlign.center, style: tx(12, c: C.dim)),
                                ),
                              for (final p in _pages)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: InteractiveViewer(minScale: 1, maxScale: 4, child: Image.memory(p, fit: BoxFit.fitWidth, gaplessPlayback: true)),
                                  ),
                                ),
                            ],
                          ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BigButton(icon: Icons.picture_as_pdf_rounded, label: 'مشاركة PDF', busy: _busy, onTap: _pages.isEmpty ? null : () => _sharePdf(inv, st)),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: <Widget>[
                        TextButton.icon(onPressed: (_busy || _pages.isEmpty) ? null : () => _shareImage(inv), icon: const Icon(Icons.image_rounded, color: C.violetL, size: 20), label: Text('صورة', style: tx(13, c: C.violetL))),
                        if (!inv.isVoid)
                          TextButton.icon(
                            onPressed: _busy ? null : () => _togglePaid(inv, st),
                            icon: Icon(inv.isPaid ? Icons.undo_rounded : Icons.check_circle_rounded, color: C.ok, size: 20),
                            label: Text(inv.isPaid ? 'إلغاء «مدفوعة»' : 'تعليم كمدفوعة', style: tx(13, c: C.ok)),
                          ),
                        if (!inv.isVoid)
                          TextButton.icon(onPressed: _busy ? null : () => _void(inv, st), icon: const Icon(Icons.block_rounded, color: C.bad, size: 20), label: Text('إلغاء الفاتورة', style: tx(13, c: C.bad))),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
