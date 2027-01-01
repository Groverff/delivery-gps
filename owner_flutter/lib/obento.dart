import 'package:flutter/material.dart';

import 'aurora.dart';
import 'dash.dart';
import 'fx.dart';
import 'omodels.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';

/// شبكة بطاقات الرئيسية (bento): بطاقة المبيعات الكبيرة، حلقة الأداء، العمال والديون، وأعمدة الأسبوع.
/// الأرقام والبيانات كلها من حسابات المالك الفعلية، والحركة من fx.dart.
class OwnerBento extends StatelessWidget {
  const OwnerBento({super.key, required this.st, required this.onTab});
  final AppState st;
  final void Function(int) onTab;

  static const List<String> _dn = <String>['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];

  List<String> _labels() {
    final wd = DateTime.now().toUtc().add(kTz).weekday; // 1..7
    return <String>[for (var i = 0; i < 7; i++) _dn[(((wd - 1 + (i - 6)) % 7) + 7) % 7]];
  }

  Widget _mini(String label, String value) {
    final dark = C.onBrand;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: dark.withValues(alpha: 0.62), w: FontWeight.w500)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: tx(15.5, c: dark, w: FontWeight.w700))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = st.totalToday;
    final yest = st.totalYesterday;
    final delta = yest > 0 ? (today - yest) / yest * 100 : null;
    final wk = List<double>.from(st.week.length == 7 ? st.week : List<double>.filled(7, 0));
    if (today > wk[6]) wk[6] = today;
    var prev = 0.0;
    for (var i = 0; i < 6; i++) {
      prev += wk[i];
    }
    final avg = prev / 6;
    final ring = avg > 0 ? today / avg : (today > 0 ? 1.0 : 0.0);
    final weekSum = wk.fold<double>(0, (a, b) => a + b);
    final dark = C.onBrand;

    final hero = TiltCard(
      child: SheenBox(
        radius: 28,
        child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          gradient: C.brand,
          borderRadius: BorderRadius.circular(28),
          boxShadow: <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.2), blurRadius: 34, spreadRadius: -10)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.trending_up_rounded, color: dark, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('مبيعات اليوم', style: tx(13, c: dark.withValues(alpha: 0.7), w: FontWeight.w600))),
                if (delta != null) DeltaChip(pct: delta, onBrand: true),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  CountUp(value: today, format: money, style: tx(40, c: dark, w: FontWeight.w800, h: 1.1)),
                  const SizedBox(width: 8),
                  Text(st.currency, style: tx(15, c: dark.withValues(alpha: 0.65), w: FontWeight.w600)),
                ],
              ),
            ),
            if (weekSum > 0) ...<Widget>[const SizedBox(height: 6), FxSpark(values: wk, color: dark.withValues(alpha: 0.85), height: 46)],
            const SizedBox(height: 10),
            Container(height: 1, color: dark.withValues(alpha: 0.14)),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                _mini('عمليات', '${st.salesToday.length}'),
                _mini('محصّل', money(st.collectedToday)),
                _mini('أمس', money(yest)),
              ],
            ),
          ],
        ),
        ),
      ),
    );

    final ringTile = DCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        children: <Widget>[
          const Align(alignment: AlignmentDirectional.centerStart, child: DLabel('الأداء مقابل المتوسط')),
          const SizedBox(height: 10),
          FxRing(
            value: ring,
            size: 100,
            color: ring >= 1 ? C.ok : C.lime,
            child: CountUp(value: ring * 100, format: (v) => '${v.round()}%', style: tx(19, w: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          Text(avg > 0 ? 'متوسط الأيام الستة ${money(avg)}' : 'لا بيانات كافية بعد', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.dim)),
        ],
      ),
    );

    final workersTile = DCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      onTap: () => onTab(1),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[const PulseDot(size: 7), const SizedBox(width: 2), const Expanded(child: DLabel('عمال على الخط'))]),
          CountUp(value: st.activeWorkers.toDouble(), format: (v) => '${v.round()}/${st.workers.length}', style: tx(24, w: FontWeight.w800)),
        ],
      ),
    );

    final debtsTile = DCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      onTap: () => onTab(2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[const Icon(Icons.account_balance_wallet_rounded, color: C.warn, size: 16), const SizedBox(width: 6), Expanded(child: DLabel(st.balancesMissing ? 'الديون' : 'الديون (${st.debtors})'))]),
          const SizedBox(height: 4),
          if (st.balancesMissing)
            Text('—', style: tx(24, w: FontWeight.w800))
          else
            FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: CountUp(value: st.totalDebts, format: money, style: tx(22, w: FontWeight.w800))),
        ],
      ),
    );

    final bars = DCard(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(child: DLabel('آخر 7 أيام')),
              Text('${money(weekSum)} ${st.currency}', style: tx(12.5, w: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 12),
          FxBars(values: wk, labels: _labels(), highlight: 6, height: 84, color: C.lime),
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
                      Expanded(child: workersTile),
                      const SizedBox(height: 10),
                      Expanded(child: debtsTile),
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
