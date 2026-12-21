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

/// بضاعة سيارة عامل: منتجاته تظهر مباشرة وتكتب الكمية الموجودة فعلًا بجانب كل منتج. بلا مستودع ولا تحميل ولا إرجاع.
class VanScreen extends StatefulWidget {
  const VanScreen({super.key, required this.workerId});
  final String workerId;

  @override
  State<VanScreen> createState() => _VanScreenState();
}

class _VanScreenState extends State<VanScreen> {
  final Map<String, TextEditingController> _ctl = <String, TextEditingController>{};
  final TextEditingController _find = TextEditingController();
  bool _busy = false;
  String _opSig = '';
  String _op = '';

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    _find.dispose();
    super.dispose();
  }

  TextEditingController _c(String pid, double cur) => _ctl.putIfAbsent(pid, () => TextEditingController(text: cur <= 0 ? '' : qtyStr(cur)));

  void _bump(String pid, double cur, double d) {
    Hx.tap();
    final c = _c(pid, cur);
    final v = parseNum(c.text) + d;
    c.text = v <= 0 ? '' : qtyStr(v);
    setState(() {});
  }

  /// منتجات العامل (أو كل المنتجات إن لم تُحدَّد) مع أي صنف في سيارته
  List<OProduct> _items(AppState st, OWorker w) {
    final q = normDigits(_find.text).trim().toLowerCase();
    final out = <OProduct>[];
    for (final p in st.products) {
      final shown = w.products.isEmpty || w.products.contains(p.id) || st.vanQtyOf(w.id, p.id) > 0;
      if (shown && (q.isEmpty || p.name.toLowerCase().contains(q) || p.company.toLowerCase().contains(q))) out.add(p);
    }
    return out;
  }

  Map<String, double> _changes(AppState st, OWorker w) {
    final out = <String, double>{};
    for (final p in st.products) {
      final c = _ctl[p.id];
      if (c == null) continue;
      final nv = parseNum(c.text);
      if ((nv - st.vanQtyOf(w.id, p.id)).abs() > 0.0001) out[p.id] = nv;
    }
    return out;
  }

  Future<void> _save(AppState st, OWorker w, Map<String, double> changes) async {
    // معرّف ثابت لنفس مجموعة التغييرات: إعادة الضغط بعد انقطاع الاتصال لا تكرّر الضبط
    final sig = changes.entries.map((e) => '${e.key}=${e.value.toStringAsFixed(2)}').join(',');
    if (sig != _opSig) {
      _opSig = sig;
      _op = uid('v');
    }
    setState(() => _busy = true);
    try {
      await st.setVan(w.id, changes, _op);
      Hx.heartbeat();
      if (mounted) {
        toast(context, 'تم حفظ كميات السيارة. تظهر عند العامل خلال أقل من دقيقة');
        Navigator.of(context).pop();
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
        final changes = _changes(st, w);
        return ScreenFrame(
          st: st,
          title: 'سيارة ${w.name}',
          child: Column(
            children: <Widget>[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: <Widget>[
                    if (st.vansMissing)
                      GlassBox(
                        tint: C.warn,
                        radius: 16,
                        padding: const EdgeInsets.all(12),
                        child: Row(children: <Widget>[
                          const Icon(Icons.info_outline_rounded, color: C.warn, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text('شغّل ملفي migrate-005-van.sql ثم migrate-006-vanset.sql مرة واحدة في Supabase.', style: tx(12.5, h: 1.45))),
                        ]),
                      )
                    else
                      Text('اكتب الكمية الموجودة فعلًا في سيارة ${w.name} لكل صنف، ثم اضغط حفظ.', style: tx(12.5, c: C.dim, h: 1.5)),
                    if (st.products.length > 8) ...<Widget>[
                      const SizedBox(height: 10),
                      Field(ctl: _find, label: 'بحث عن منتج', icon: Icons.search_rounded, onChanged: (_) => setState(() {})),
                    ],
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 30),
                        child: EmptyState(icon: Icons.inventory_2_rounded, title: 'لا توجد منتجات', hint: 'أضف منتجات من تبويب المنتجات، واختر منتجات العامل من صفحة تعديله.'),
                      ),
                    for (final p in list) _row(st, w, p),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 14 + MediaQuery.of(context).padding.bottom),
                child: BigButton(
                  icon: Icons.check_rounded,
                  label: changes.isEmpty ? 'غيّر كمية ثم احفظ' : 'حفظ ${changes.length} تغيير',
                  busy: _busy,
                  onTap: (changes.isEmpty || st.vansMissing) ? null : () => _save(st, w, changes),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(AppState st, OWorker w, OProduct p) {
    final cur = st.vanQtyOf(w.id, p.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassBox(
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                PhotoThumb(path: p.photo, icon: Icons.inventory_2_rounded, color: C.violetL, size: 46, radius: 14),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(14, w: FontWeight.w600, h: 1.3)),
                      const SizedBox(height: 2),
                      Text('الآن: ${qtyStr(cur)} ${p.unit}', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _stepper(p.id, cur),
              ],
            ),
            if (p.hasBox)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    _boxBtn('+ صندوق (${qtyStr(p.perBox)})', () => _bump(p.id, cur, p.perBox)),
                    _boxBtn('− صندوق', () => _bump(p.id, cur, -p.perBox)),
                    if (boxText(parseNum(_c(p.id, cur).text), p.perBox).isNotEmpty) Text(boxText(parseNum(_c(p.id, cur).text), p.perBox), style: tx(11.5, c: C.glow, w: FontWeight.w600)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _boxBtn(String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: C.violet.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.violetL)),
        child: Text(label, style: tx(12, w: FontWeight.w600)),
      ),
    );
  }

  Widget _stepper(String pid, double cur) {
    Widget btn(IconData icon, double d) {
      return Pressable(
        onTap: () => _bump(pid, cur, d),
        child: Container(
          width: 34,
          height: 40,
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
          btn(Icons.remove_rounded, -1),
          SizedBox(
            width: 58,
            child: TextField(
              controller: _c(pid, cur),
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,٠-٩٫]'))],
              style: tx(15, w: FontWeight.w700),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(isDense: true, hintText: '0', hintStyle: tx(15, c: C.faint), contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11)),
            ),
          ),
          btn(Icons.add_rounded, 1),
        ],
      ),
    );
  }
}
