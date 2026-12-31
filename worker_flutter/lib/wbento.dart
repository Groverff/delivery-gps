import 'package:flutter/material.dart';

import 'fx.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';

/// بطاقات رئيسية العامل (bento): مبيعات اليوم، تقدّم خطة اليوم، التوصيلات والنقد، وأعمدة الأسبوع.
class WorkerBento extends StatelessWidget {
  const WorkerBento({super.key, required this.st});
  final AppState st;

  static const List<String> _dn = <String>['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];

  List<String> _labels() {
    final wd = DateTime.now().weekday; // 1..7
    return <String>[for (var i = 0; i < 7; i++) _dn[(((wd - 1 + (i - 6)) % 7) + 7) % 7]];
  }

  Widget _label(String t) => Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim, w: FontWeight.w500));

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(14)}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: C.line)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sold = st.soldToday;
    final wk = st.weekTotals();
    final weekSum = wk.fold<double>(0, (a, b) => a + b);
    var prev = 0.0;
    for (var i = 0; i < 6; i++) {
      prev += wk[i];
    }
    final avg = prev / 6;
    final delta = avg > 0 ? (sold - avg) / avg * 100 : null;

    var done = 0;
    var total = 0;
    for (final t in st.tasks) {
      if (st.shopById(toS(t['shopId'])) == null) continue;
      total++;
      if (t['status'] == 'done') done++;
    }
    final plan = total > 0 ? done / total : 0.0;

    final hero = TiltCard(
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          gradient: C.brand,
          borderRadius: BorderRadius.circular(28),
          boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.35), blurRadius: 34, spreadRadius: -8)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.trending_up_rounded, color: C.onBrand, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('مبيعاتي اليوم', style: tx(13, c: C.onBrand.withValues(alpha: 0.75), w: FontWeight.w600))),
                if (delta != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                      Icon(delta >= 0 ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, size: 18, color: C.onBrand),
                      Text('${delta.abs().toStringAsFixed(delta.abs() >= 10 ? 0 : 1)}%', textDirection: TextDirection.ltr, style: tx(11.5, c: C.onBrand, w: FontWeight.w700)),
                    ]),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CountUp(value: sold, format: money, style: tx(40, c: C.onBrand, w: FontWeight.w800, h: 1.1)),
                  const SizedBox(width: 8),
                  Text(st.currency, style: tx(15, c: C.onBrand.withValues(alpha: 0.7), w: FontWeight.w600)),
                ],
              ),
            ),
            if (weekSum > 0) ...<Widget>[const SizedBox(height: 6), FxSpark(values: wk, color: Colors.white.withValues(alpha: 0.9), height: 44)],
            const SizedBox(height: 4),
            Text(avg > 0 ? 'مقارنة بمتوسط الأيام الستة الماضية (${money(avg)})' : 'ابدأ أول توصيلة لترى المقارنة', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11, c: C.onBrand.withValues(alpha: 0.65))),
          ],
        ),
      ),
    );

    final ringTile = _card(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        children: <Widget>[
          Align(alignment: AlignmentDirectional.centerStart, child: _label('خطة اليوم')),
          const SizedBox(height: 10),
          FxRing(
            value: plan,
            size: 100,
            color: plan >= 1 && total > 0 ? C.ok : C.violet,
            child: CountUp(value: done.toDouble(), format: (v) => '${v.round()}/$total', style: tx(20, w: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          Text(total == 0 ? 'لا خطة لليوم' : (done >= total ? 'أنجزت كل المحطات' : 'متبقٍ ${total - done} من المحطات'), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.dim)),
        ],
      ),
    );

    final deliveries = _card(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[const Icon(Icons.receipt_long_rounded, color: C.violetL, size: 16), const SizedBox(width: 6), Expanded(child: _label('توصيلات اليوم'))]),
          const SizedBox(height: 4),
          CountUp(value: st.salesToday.length.toDouble(), format: (v) => '${v.round()}', style: tx(26, w: FontWeight.w800)),
        ],
      ),
    );

    final cash = _card(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[const Icon(Icons.payments_rounded, color: C.ok, size: 16), const SizedBox(width: 6), Expanded(child: _label('محصّل نقدًا'))]),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: CountUp(value: st.cashToday, format: money, style: tx(22, w: FontWeight.w800))),
        ],
      ),
    );

    final bars = _card(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[Expanded(child: _label('آخر 7 أيام')), Text('${money(weekSum)} ${st.currency}', style: tx(12.5, w: FontWeight.w700))]),
          const SizedBox(height: 12),
          FxBars(values: wk, labels: _labels(), highlight: 6, height: 80),
        ],
      ),
    );

    return Column(
      children: <Widget>[
        Stagger(index: 0, child: hero),
        const SizedBox(height: 10),
        Stagger(
          index: 1,
          child: SizedBox(
            height: 196,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: ringTile),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Expanded(child: deliveries),
                      const SizedBox(height: 10),
                      Expanded(child: cash),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Stagger(index: 2, child: bars),
      ],
    );
  }
}
