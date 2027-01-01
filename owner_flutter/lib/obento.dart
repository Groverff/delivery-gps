import 'package:flutter/material.dart';

import 'charts.dart';
import 'dash.dart';
import 'fx.dart';
import 'omodels.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

/// لوحة تشغيل المالك — تصميم عمليات كثيف مستوحى من لوحات الأساطيل المؤسسية.
/// جميع الأرقام تُقرأ من AppState؛ لا توجد بيانات عرض ثابتة أو محاكاة.
class OwnerBento extends StatelessWidget {
  const OwnerBento({super.key, required this.st, required this.onTab, this.onOrders, this.onIssues, this.onDueShops});
  final AppState st;
  final void Function(int) onTab;
  final VoidCallback? onOrders;
  final VoidCallback? onIssues;
  final VoidCallback? onDueShops;

  static const List<String> _days = <String>['إث', 'ثل', 'أر', 'خم', 'جم', 'سب', 'أح'];

  List<String> _labels() {
    final wd = DateTime.now().toUtc().add(kTz).weekday;
    return <String>[for (var i = 0; i < 7; i++) _days[(((wd - 1 + (i - 6)) % 7) + 7) % 7]];
  }

  List<OWorker> _fleet() {
    final xs = st.workers.where((w) => w.active).toList();
    xs.sort((a, b) {
      final rank = <String, int>{'moving': 0, 'live': 1, 'late': 2, 'lost': 3, 'off': 4, 'none': 5};
      final ra = rank[st.statusOf(a).kind] ?? 6;
      final rb = rank[st.statusOf(b).kind] ?? 6;
      if (ra != rb) return ra.compareTo(rb);
      return st.workerTotalToday(b.id).compareTo(st.workerTotalToday(a.id));
    });
    return xs.take(4).toList();
  }

  List<MapEntry<String, double>> _topDebts() {
    final xs = st.balances.entries.where((e) => e.value > 0.5).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return xs.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final today = st.totalToday;
    final yesterday = st.totalYesterday;
    final delta = yesterday > 0 ? (today - yesterday) / yesterday * 100 : null;
    final week = List<double>.from(st.week.length == 7 ? st.week : List<double>.filled(7, 0));
    if (today > week[6]) week[6] = today;
    final weekTotal = week.fold<double>(0, (a, b) => a + b);
    final prevAverage = week.take(6).fold<double>(0, (a, b) => a + b) / 6;
    final performance = prevAverage > 0 ? today / prevAverage : (today > 0 ? 1.0 : 0.0);
    final lowStock = st.products.where((p) => p.lowStock).toList();
    final fleet = _fleet();
    final topDebts = _topDebts();
    final online = st.workers.where((w) {
      if (!w.active) return false;
      final k = st.statusOf(w).kind;
      return k == 'moving' || k == 'live';
    }).length;
    final late = st.workers.where((w) => w.active && (st.statusOf(w).kind == 'late' || st.statusOf(w).kind == 'lost')).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _sectionHead('ملخص العمليات', 'LIVE OPERATIONS', icon: Icons.dashboard_customize_rounded),
        _RevenueHero(st: st, today: today, yesterday: yesterday, delta: delta, week: week),
        const SizedBox(height: 10),
        _MetricGrid(
          cards: <_MetricData>[
            _MetricData('المبالغ المحصّلة', money(st.collectedToday), 'اليوم', Icons.payments_rounded, C.glow, onTap: () => onTab(2)),
            _MetricData('إجمالي الديون', st.balancesMissing ? '—' : money(st.totalDebts), '${st.debtors} عميل', Icons.account_balance_wallet_rounded, C.warn, onTap: () => onTab(2)),
            _MetricData('العمال على الخط', '$online', 'من ${st.workers.where((w) => w.active).length} عامل نشط', Icons.local_shipping_rounded, C.purple, onTap: () => onTab(1)),
            _MetricData('طلبات جديدة', '${st.newOrders}', st.ordersMissing ? 'الخدمة غير مفعّلة' : 'بانتظار المعالجة', Icons.shopping_basket_rounded, C.info, onTap: onOrders),
          ],
        ),
        const SizedBox(height: 10),
        _AnalyticsPanel(week: week, labels: _labels(), weekTotal: weekTotal, performance: performance, average: prevAverage, currency: st.currency),
        const SizedBox(height: 10),
        _FleetPanel(workers: fleet, online: online, late: late, onTap: () => onTab(1), st: st),
        const SizedBox(height: 10),
        _PriorityPanel(st: st, lowStock: lowStock.length, onTab: onTab, onOrders: onOrders, onIssues: onIssues, onDueShops: onDueShops),
        if (topDebts.isNotEmpty && !st.balancesMissing) ...<Widget>[
          const SizedBox(height: 10),
          _DebtPanel(entries: topDebts, st: st, onTap: () => onTab(2)),
        ],
        const SizedBox(height: 10),
        _ResourceStrip(st: st, onTab: onTab),
      ],
    );
  }

  Widget _sectionHead(String title, String kicker, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 17, color: C.violetL), const SizedBox(width: 7)],
          Expanded(child: Text(title, style: tx(15, w: FontWeight.w800))),
          Text(kicker, textDirection: TextDirection.ltr, style: tx(8.5, c: C.faint, w: FontWeight.w700, ls: 1.1)),
        ],
      ),
    );
  }
}

class _RevenueHero extends StatelessWidget {
  const _RevenueHero({required this.st, required this.today, required this.yesterday, required this.delta, required this.week});
  final AppState st;
  final double today;
  final double yesterday;
  final double? delta;
  final List<double> week;

  @override
  Widget build(BuildContext context) {
    return DCard(
      radius: 25,
      padding: const EdgeInsets.all(1.2),
      edge: C.purple,
      color: C.surface,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: <Color>[Color(0xFF242039), Color(0xFF151A24), Color(0xFF10141B)]),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Container(width: 34, height: 34, decoration: BoxDecoration(color: C.purple.withValues(alpha: .16), borderRadius: BorderRadius.circular(11)), child: const Icon(Icons.insights_rounded, color: C.violetL, size: 19)),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text('إيرادات اليوم', style: tx(13, w: FontWeight.w700)), Text('مؤشر المبيعات والتحصيل', style: tx(10, c: C.dim))])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: C.glow.withValues(alpha: .10), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.glow.withValues(alpha: .22))), child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[const PulseDot(size: 6), const SizedBox(width: 5), Text('مباشر', style: tx(9.5, c: C.glow, w: FontWeight.w700))])),
            ]),
            const SizedBox(height: 15),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: <Widget>[CountUp(value: today, format: money, style: tx(35, w: FontWeight.w800, h: 1.0)), const SizedBox(width: 6), Text(st.currency, style: tx(12, c: C.dim, w: FontWeight.w600))])),
                const SizedBox(height: 7),
                Row(children: <Widget>[if (delta != null) DeltaChip(pct: delta!), const SizedBox(width: 6), Text('مقارنة بالأمس', style: tx(10, c: C.dim))]),
              ])),
              SizedBox(width: 116, child: FxSpark(values: week, color: C.glow, height: 48)),
            ]),
            const SizedBox(height: 13),
            Container(height: 1, color: Colors.white.withValues(alpha: .07)),
            const SizedBox(height: 11),
            Row(children: <Widget>[
              _HeroFoot(label: 'عدد العمليات', value: '${st.salesToday.length}'),
              _HeroFoot(label: 'المحصّل اليوم', value: money(st.collectedToday)),
              _HeroFoot(label: 'مبيعات أمس', value: money(yesterday)),
            ]),
          ],
        ),
      ),
    );
  }
}

class _HeroFoot extends StatelessWidget {
  const _HeroFoot({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(9.5, c: C.dim)), const SizedBox(height: 3), FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(value, style: tx(13, w: FontWeight.w800)))]));
}

class _MetricData {
  const _MetricData(this.label, this.value, this.sub, this.icon, this.color, {this.onTap});
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.cards});
  final List<_MetricData> cards;
  @override
  Widget build(BuildContext context) => GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: cards.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 9, mainAxisSpacing: 9, mainAxisExtent: 112),
        itemBuilder: (context, i) {
          final d = cards[i];
          return DCard(
            radius: 19,
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
            onTap: d.onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Row(children: <Widget>[Container(width: 28, height: 28, decoration: BoxDecoration(color: d.color.withValues(alpha: .13), borderRadius: BorderRadius.circular(9)), child: Icon(d.icon, color: d.color, size: 16)), const Spacer(), Icon(Icons.north_east_rounded, color: C.faint, size: 13)]),
              const Spacer(),
              Text(d.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(21, w: FontWeight.w800)),
              const SizedBox(height: 2),
              Row(children: <Widget>[Expanded(child: Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(10.5, c: C.dim, w: FontWeight.w600))), Text(d.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(8.5, c: d.color, w: FontWeight.w600))]),
            ]),
          );
        },
      );
}

class _AnalyticsPanel extends StatelessWidget {
  const _AnalyticsPanel({required this.week, required this.labels, required this.weekTotal, required this.performance, required this.average, required this.currency});
  final List<double> week;
  final List<String> labels;
  final double weekTotal;
  final double performance;
  final double average;
  final String currency;

  @override
  Widget build(BuildContext context) => DCard(
        radius: 23,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Row(children: <Widget>[const Expanded(child: Text('تحليل الأداء', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.text))), Text('آخر 7 أيام', style: tx(10, c: C.dim))]),
          const SizedBox(height: 4),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text('إجمالي المبيعات', style: tx(10, c: C.dim)), const SizedBox(height: 3), Text('${money(weekTotal)} $currency', style: tx(17, w: FontWeight.w800))])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: C.purple.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: Text('مقارنة المتوسط ${average > 0 ? '${(performance * 100).round()}%' : '—'}', style: tx(9, c: C.violetL, w: FontWeight.w700))),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
            Expanded(child: AreaChart(a: week, labels: labels, color: C.purple, height: 126)),
            const SizedBox(width: 5),
            Column(children: <Widget>[
              FxRing(value: performance, size: 66, color: performance >= 1 ? C.glow : C.purple, child: Text(average > 0 ? '${(performance * 100).round()}%' : '—', style: tx(12, w: FontWeight.w800))),
              const SizedBox(height: 4),
              Text('مقابل المتوسط', style: tx(8.5, c: C.dim)),
            ]),
          ]),
        ]),
      );
}

class _FleetPanel extends StatelessWidget {
  const _FleetPanel({required this.workers, required this.online, required this.late, required this.onTap, required this.st});
  final List<OWorker> workers;
  final int online;
  final int late;
  final VoidCallback onTap;
  final AppState st;

  @override
  Widget build(BuildContext context) => DCard(
        radius: 23,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Row(children: <Widget>[const Expanded(child: Text('حالة الأسطول والعمال', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.text))), _SmallAction(label: 'عرض الكل', onTap: onTap)]),
          const SizedBox(height: 10),
          Row(children: <Widget>[
            _FleetCount(label: 'على الخط', value: '$online', color: C.glow),
            const SizedBox(width: 7),
            _FleetCount(label: 'إشارة متأخرة', value: '$late', color: late > 0 ? C.warn : C.dim),
            const SizedBox(width: 7),
            _FleetCount(label: 'الأسطول النشط', value: '${st.workers.where((w) => w.active).length}', color: C.purple),
          ]),
          const SizedBox(height: 8),
          if (workers.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 15), child: Text('لا توجد بيانات عمال لعرضها بعد.', textAlign: TextAlign.center, style: tx(11.5, c: C.dim)))
          else
            for (final w in workers) _FleetWorkerRow(worker: w, st: st, onTap: onTap),
        ]),
      );
}

class _FleetCount extends StatelessWidget {
  const _FleetCount({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9), decoration: BoxDecoration(color: color.withValues(alpha: .07), borderRadius: BorderRadius.circular(13), border: Border.all(color: color.withValues(alpha: .15))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(value, style: tx(17, w: FontWeight.w800, c: color)), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(9, c: C.dim))])));
}

class _FleetWorkerRow extends StatelessWidget {
  const _FleetWorkerRow({required this.worker, required this.st, required this.onTap});
  final OWorker worker;
  final AppState st;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final status = st.statusOf(worker);
    final live = st.liveOf(worker.id);
    final total = st.workerTotalToday(worker.id);
    final count = st.workerCountToday(worker.id);
    final progress = worker.target > 0 ? (total / worker.target).clamp(0.0, 1.0).toDouble() : 0.0;
    return Pressable(onTap: onTap, scale: .99, child: Padding(padding: const EdgeInsets.only(top: 9), child: Row(children: <Widget>[
      Container(width: 35, height: 35, decoration: BoxDecoration(color: worker.col.withValues(alpha: .16), borderRadius: BorderRadius.circular(11)), child: Icon(Icons.local_shipping_rounded, color: worker.col, size: 18)),
      const SizedBox(width: 9),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[Expanded(child: Text(worker.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, w: FontWeight.w700))), Container(width: 6, height: 6, decoration: BoxDecoration(color: status.color, shape: BoxShape.circle)), const SizedBox(width: 4), Text(status.label, style: tx(9, c: status.color, w: FontWeight.w600))]),
        const SizedBox(height: 3),
        Text('${worker.vehicle.isEmpty ? 'مركبة غير محددة' : worker.vehicle} • ${live == null ? 'لا توجد إشارة موقع' : 'آخر تحديث ${agoOf(live.ts)}'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(9, c: C.faint)),
        if (!st.vansMissing) Padding(padding: const EdgeInsets.only(top: 2), child: Text('${st.vanKinds(worker.id)} أصناف في السيارة', style: tx(8.5, c: C.dim))),
        if (worker.target > 0) ...<Widget>[const SizedBox(height: 5), ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: progress, minHeight: 3, backgroundColor: C.surface3, valueColor: AlwaysStoppedAnimation<Color>(worker.col)))],
      ])),
      const SizedBox(width: 8),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: <Widget>[Text(money(total), style: tx(11.5, w: FontWeight.w800)), Text('$count عملية', style: tx(9, c: C.dim))]),
    ])));
  }
}

class _PriorityPanel extends StatelessWidget {
  const _PriorityPanel({required this.st, required this.lowStock, required this.onTab, this.onOrders, this.onIssues, this.onDueShops});
  final AppState st;
  final int lowStock;
  final void Function(int) onTab;
  final VoidCallback? onOrders;
  final VoidCallback? onIssues;
  final VoidCallback? onDueShops;
  @override
  Widget build(BuildContext context) {
    final items = <_PriorityData>[
      if (st.newOrders > 0) _PriorityData(Icons.shopping_basket_rounded, C.info, '${st.newOrders} طلبات جديدة', 'تحتاج إلى مراجعة وإسناد', onOrders),
      if (st.issues.isNotEmpty) _PriorityData(Icons.report_problem_rounded, C.warn, '${st.issues.length} ملاحظات من العملاء', 'توجد ملاحظات على وصولات التسليم', onIssues),
      if (lowStock > 0) _PriorityData(Icons.inventory_2_rounded, C.bad, '$lowStock منتجات منخفضة المخزون', 'راجع الكميات قبل جولة التوزيع', () => onTab(3)),
      if (st.dueShops.isNotEmpty) _PriorityData(Icons.notifications_active_rounded, C.purple, '${st.dueShops.length} محلات تحتاج تذكيراً', 'تجاوزت وتيرة الشراء المعتادة', onDueShops),
    ];
    return DCard(radius: 23, padding: const EdgeInsets.fromLTRB(14, 13, 14, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      Row(children: <Widget>[const Expanded(child: Text('قائمة الأولويات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.text))), Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: (items.isEmpty ? C.glow : C.warn).withValues(alpha: .12), borderRadius: BorderRadius.circular(10)), child: Text(items.isEmpty ? 'كل شيء مستقر' : '${items.length} تنبيهات', style: tx(9, c: items.isEmpty ? C.glow : C.warn, w: FontWeight.w700)))]),
      const SizedBox(height: 7),
      if (items.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(children: <Widget>[const Icon(Icons.verified_rounded, color: C.glow, size: 19), const SizedBox(width: 8), Text('لا توجد تنبيهات عاجلة حالياً.', style: tx(11.5, c: C.dim))]))
      else for (final item in items) Padding(padding: const EdgeInsets.only(top: 7), child: Pressable(onTap: item.action, child: Row(children: <Widget>[Container(width: 30, height: 30, decoration: BoxDecoration(color: item.color.withValues(alpha: .12), borderRadius: BorderRadius.circular(9)), child: Icon(item.icon, color: item.color, size: 16)), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(item.title, style: tx(11, w: FontWeight.w700)), Text(item.subtitle, style: tx(9.5, c: C.dim))])), const Icon(Icons.chevron_left_rounded, color: C.faint, size: 17)]))),
    ]));
  }
}

class _PriorityData {
  const _PriorityData(this.icon, this.color, this.title, this.subtitle, this.action);
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? action;
}

class _DebtPanel extends StatelessWidget {
  const _DebtPanel({required this.entries, required this.st, required this.onTap});
  final List<MapEntry<String, double>> entries;
  final AppState st;
  final VoidCallback onTap;
  String _shopName(String id) {
    final shop = st.shopById(id);
    return shop == null ? 'عميل' : st.placeName(shop);
  }
  @override
  Widget build(BuildContext context) => DCard(radius: 23, padding: const EdgeInsets.fromLTRB(14, 13, 14, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
    Row(children: <Widget>[const Expanded(child: Text('أعلى أرصدة العملاء', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.text))), _SmallAction(label: 'كشف الديون', onTap: onTap)]),
    const SizedBox(height: 7),
    for (var i = 0; i < entries.length; i++) ...<Widget>[
      if (i > 0) const Divider(height: 13, color: C.line),
      Row(children: <Widget>[Container(width: 27, height: 27, alignment: Alignment.center, decoration: BoxDecoration(color: C.warn.withValues(alpha: .10), borderRadius: BorderRadius.circular(8)), child: Text('${i + 1}', style: tx(10, c: C.warn, w: FontWeight.w800))), const SizedBox(width: 9), Expanded(child: Text(_shopName(entries[i].key), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, w: FontWeight.w600))), Text(money(entries[i].value), style: tx(12, c: C.warn, w: FontWeight.w800))]),
    ],
  ]));
}


class _ResourceStrip extends StatelessWidget {
  const _ResourceStrip({required this.st, required this.onTab});
  final AppState st;
  final void Function(int) onTab;
  @override
  Widget build(BuildContext context) => DCard(radius: 21, padding: const EdgeInsets.fromLTRB(13, 12, 13, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
    Text('موارد النظام', style: tx(12.5, w: FontWeight.w800)),
    const SizedBox(height: 9),
    Row(children: <Widget>[
      _ResourceMetric(icon: Icons.groups_rounded, label: 'العمال', value: '${st.workers.length}', accent: C.purple, onTap: () => onTab(1)),
      const SizedBox(width: 7),
      _ResourceMetric(icon: Icons.storefront_rounded, label: 'العملاء', value: '${st.shops.length}', accent: C.glow, onTap: () => onTab(2)),
      const SizedBox(width: 7),
      _ResourceMetric(icon: Icons.inventory_2_rounded, label: 'المنتجات', value: '${st.products.length}', accent: C.info, onTap: () => onTab(3)),
    ]),
  ]));
}

class _ResourceMetric extends StatelessWidget {
  const _ResourceMetric({required this.icon, required this.label, required this.value, required this.accent, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: Pressable(onTap: onTap, scale: .98, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9), decoration: BoxDecoration(color: accent.withValues(alpha: .07), borderRadius: BorderRadius.circular(12), border: Border.all(color: accent.withValues(alpha: .15))), child: Row(children: <Widget>[Icon(icon, color: accent, size: 15), const SizedBox(width: 5), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(value, style: tx(14, w: FontWeight.w800)), Text(label, style: tx(9, c: C.dim))]))]))));
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(onTap: onTap, child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[Text(label, style: tx(10, c: C.violetL, w: FontWeight.w700)), const SizedBox(width: 2), const Icon(Icons.chevron_left_rounded, color: C.violetL, size: 15)]));
}
