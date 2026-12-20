import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'omodels.dart';
import 'photo.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

/// تحميل سيارة عامل من المستودع، أو إرجاع بضاعة منها إلى المستودع.
/// العامل لا يستطيع بيع صنف ما لم يكن في سيارته، لذلك هذه الشاشة هي التي تجعل «بضاعة سيارتي» تمتلئ عنده.
class VanScreen extends StatefulWidget {
  const VanScreen({super.key, required this.workerId, this.back = false});
  final String workerId;
  final bool back;

  @override
  State<VanScreen> createState() => _VanScreenState();
}

class _VanScreenState extends State<VanScreen> {
  late bool _back;
  final Map<String, TextEditingController> _ctl = <String, TextEditingController>{};
  final Map<String, String> _opIds = <String, String>{};
  final Map<String, String> _errs = <String, String>{};
  final TextEditingController _find = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _back = widget.back;
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    _find.dispose();
    super.dispose();
  }

  TextEditingController _c(String pid) => _ctl.putIfAbsent(pid, () => TextEditingController());

  double _qty(String pid) => parseNum(_c(pid).text);

  void _setQty(String pid, double v) {
    final x = v < 0 ? 0.0 : v;
    _c(pid).text = x == 0 ? '' : qtyStr(x);
    _errs.remove(pid);
    setState(() {});
  }

  void _switch(bool back) {
    if (_back == back) return;
    Hx.tap();
    for (final c in _ctl.values) {
      c.text = '';
    }
    _errs.clear();
    _opIds.clear();
    setState(() => _back = back);
  }

  /// المنتجات المعروضة: عند التحميل منتجات العامل (أو الكل إن لم تُحدَّد) مع أي صنف في سيارته؛ وعند الإرجاع ما في سيارته فقط.
  List<OProduct> _items(AppState st, OWorker w) {
    final van = st.vanOf(w.id);
    final q = normDigits(_find.text).trim().toLowerCase();
    bool match(OProduct p) => q.isEmpty || p.name.toLowerCase().contains(q) || p.company.toLowerCase().contains(q);
    final out = <OProduct>[];
    for (final p in st.products) {
      final inVan = (van[p.id] ?? 0) > 0;
      final shown = _back ? inVan : (w.products.isEmpty || w.products.contains(p.id) || inVan);
      if (shown && match(p)) out.add(p);
    }
    return out;
  }

  double _max(AppState st, OWorker w, OProduct p) => _back ? st.vanQtyOf(w.id, p.id) : p.stock;

  Future<void> _submit(AppState st, OWorker w, List<OProduct> list) async {
    final items = <String, double>{};
    for (final p in list) {
      final q = _qty(p.id);
      if (q > 0) items[p.id] = q;
    }
    if (items.isEmpty) return;
    for (final p in list) {
      final q = items[p.id];
      if (q != null && q > _max(st, w, p) + 0.0001) {
        toast(context, _back ? 'الكمية أكبر مما في السيارة' : 'الكمية أكبر من مخزون المستودع', bad: true);
        return;
      }
    }
    // معرّف ثابت لكل (صنف، نوع، كمية): لو انقطع الاتصال بعد وصول الطلب وأعدت الضغط لا يتكرر التحميل
    final ops = <String, String>{};
    items.forEach((pid, q) {
      final sig = '${_back ? 'r' : 'l'}${q.toStringAsFixed(2)}';
      final cur = _opIds[pid];
      if (cur == null || !cur.startsWith('$sig|')) _opIds[pid] = '$sig|${uid('m')}';
      ops[pid] = _opIds[pid]!.split('|').last;
    });
    setState(() {
      _busy = true;
      _errs.clear();
    });
    try {
      final failed = await st.moveVan(w.id, items, ops, back: _back);
      if (!mounted) return;
      for (final pid in items.keys) {
        if (!failed.containsKey(pid)) {
          _c(pid).text = '';
          _opIds.remove(pid);
        }
      }
      if (failed.isEmpty) {
        Hx.heartbeat();
        toast(context, _back ? 'تم إرجاع البضاعة إلى المستودع' : 'تم تحميل السيارة. تظهر عند العامل خلال أقل من دقيقة');
        Navigator.of(context).pop();
      } else {
        Hx.warn();
        setState(() => _errs.addAll(failed));
        toast(context, 'تعذّر ${failed.length} من ${items.length}. راجع الأسطر الحمراء', bad: true);
      }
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
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final w = st.workerById(widget.workerId);
        if (w == null) {
          return ScreenFrame(st: st, title: 'سيارة', child: const EmptyState(icon: Icons.person_off_rounded, title: 'لم يعد هذا العامل موجودًا'));
        }
        final list = _items(st, w);
        var n = 0;
        var over = false;
        for (final p in list) {
          final q = _qty(p.id);
          if (q > 0) {
            n++;
            if (q > _max(st, w, p) + 0.0001) over = true;
          }
        }
        return ScreenFrame(
          st: st,
          title: _back ? 'إرجاع من سيارة ${w.name}' : 'تحميل سيارة ${w.name}',
          child: Column(
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: <Widget>[
                    Row(children: <Widget>[
                      Chip2(label: 'تحميل في السيارة', icon: Icons.south_east_rounded, on: !_back, onTap: () => _switch(false)),
                      Chip2(label: 'إرجاع إلى المستودع', icon: Icons.undo_rounded, on: _back, color: C.warn, onTap: () => _switch(true)),
                    ]),
                    const SizedBox(height: 10),
                    if (st.vansMissing)
                      GlassBox(
                        tint: C.warn,
                        radius: 16,
                        padding: const EdgeInsets.all(12),
                        child: Row(children: <Widget>[
                          const Icon(Icons.info_outline_rounded, color: C.warn, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text('لتفعيل التحميل شغّل ملف migrate-005-van.sql مرة واحدة في Supabase.', style: tx(12.5, h: 1.45))),
                        ]),
                      )
                    else
                      Text(
                        _back ? 'اختر الكمية التي تعود من السيارة إلى المستودع.' : 'اختر الكمية لكل صنف. تنقص من المستودع وتظهر في «بضاعة سيارتي» عند العامل.',
                        style: tx(12.5, c: C.dim, h: 1.5),
                      ),
                    if (st.products.length > 8) ...<Widget>[
                      const SizedBox(height: 10),
                      Field(ctl: _find, label: 'بحث عن منتج', icon: Icons.search_rounded, onChanged: (_) => setState(() {})),
                    ],
                    const SizedBox(height: 6),
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 30),
                        child: EmptyState(
                          icon: _back ? Icons.inbox_rounded : Icons.inventory_2_rounded,
                          title: _back ? 'السيارة فارغة' : 'لا توجد منتجات',
                          hint: _back ? 'لا يوجد ما يُرجَع إلى المستودع.' : 'أضف منتجات أولًا من تبويب المنتجات.',
                        ),
                      ),
                    for (final p in list) _row(st, w, p),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 14 + MediaQuery.of(context).padding.bottom),
                child: BigButton(
                  icon: _back ? Icons.undo_rounded : Icons.local_shipping_rounded,
                  label: n == 0 ? (_back ? 'اختر ما تُرجعه' : 'اختر ما تحمّله') : (_back ? 'إرجاع $n صنف' : 'تحميل $n صنف'),
                  busy: _busy,
                  onTap: (n == 0 || over || st.vansMissing) ? null : () => _submit(st, w, list),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(AppState st, OWorker w, OProduct p) {
    final inVan = st.vanQtyOf(w.id, p.id);
    final q = _qty(p.id);
    final max = _max(st, w, p);
    final tooMuch = q > max + 0.0001;
    final err = _errs[p.id];
    final cap = _back ? 'في السيارة ${qtyStr(inVan)} ${p.unit}' : 'المستودع ${qtyStr(p.stock)} • السيارة ${qtyStr(inVan)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassBox(
        radius: 18,
        tint: (tooMuch || err != null) ? C.bad : null,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: 46, radius: 14),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14, w: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(cap, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: (!_back && p.lowStock) ? C.warn : C.dim)),
                    ],
                  ),
                ),
                _stepper(p, q, max),
              ],
            ),
            if (tooMuch) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_back ? 'أكثر مما في السيارة (${qtyStr(max)})' : 'أكثر من مخزون المستودع (${qtyStr(max)})', style: tx(11.5, c: C.bad))),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err, style: tx(11.5, c: C.bad))),
          ],
        ),
      ),
    );
  }

  Widget _stepper(OProduct p, double q, double max) {
    Widget btn(IconData icon, VoidCallback onTap) {
      return Pressable(
        onTap: () {
          Hx.tap();
          onTap();
        },
        child: Container(
          width: 34,
          height: 38,
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: Icon(icon, size: 19, color: C.violetL),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          btn(Icons.remove_rounded, () => _setQty(p.id, q - 1)),
          SizedBox(
            width: 58,
            child: TextField(
              controller: _c(p.id),
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,٠-٩٫]'))],
              style: tx(15, w: FontWeight.w700),
              onChanged: (_) => setState(() => _errs.remove(p.id)),
              decoration: InputDecoration(isDense: true, hintText: '0', hintStyle: tx(15, c: C.faint), contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10)),
            ),
          ),
          btn(Icons.add_rounded, () => _setQty(p.id, q + 1)),
        ],
      ),
    );
  }
}
