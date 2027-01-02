import 'package:flutter/material.dart';

import 'fx.dart';
import 'launch.dart';
import 'omodels.dart';
import 'photo.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

// ─────────────────────────────────────────────────────────────────────────
// مكوّنات «لوحة القيادة» لتطبيق المالك: شريط أرقام حيّ، طابور تنبيهات بالأولوية،
// خط زمني للنشاط، ولوحة عمال بأعمدة حسب الحالة. مكتوبة من الصفر لهذا المشروع.
// ─────────────────────────────────────────────────────────────────────────

// ───────────────────── شريط الأرقام ─────────────────────

class StatPillData {
  const StatPillData(this.icon, this.label, this.value, {this.color = C.dim, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;
}

/// شريط أقراص صغيرة بأهم الأرقام الآن (يُمرَّر أفقيًا) — على نسق شريط الحالة العلوي في لوحات الأساطيل.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items});
  final List<StatPillData> items;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            Stagger(index: i, step: 55, dy: 10, child: _pill(items[i])),
          ],
        ],
      ),
    );
  }

  Widget _pill(StatPillData d) {
    return Pressable(
      onTap: d.onTap,
      scale: 0.96,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.line)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(d.icon, size: 15, color: d.color),
            const SizedBox(width: 6),
            Text(d.label, style: tx(11, c: C.dim)),
            const SizedBox(width: 6),
            Text(d.value, style: tx(13, w: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ───────────────────── طابور التنبيهات ─────────────────────

enum Sev { critical, warning, info }

class QItem {
  const QItem(this.sev, this.icon, this.title, this.sub, this.onTap);
  final Sev sev;
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback? onTap;
}

Color _sevColor(Sev s) => s == Sev.critical ? C.bad : (s == Sev.warning ? C.warn : C.violetL);
String _sevLabel(Sev s) => s == Sev.critical ? 'حرج' : (s == Sev.warning ? 'تحذير' : 'معلومة');

/// تنبيهات مرتّبة بالأولوية (حرج ثم تحذير ثم معلومة) بشريط لوني جانبي وشارة خطورة.
class AlertQueue extends StatefulWidget {
  const AlertQueue({super.key, required this.items, this.shown = 4});
  final List<QItem> items;
  final int shown;

  @override
  State<AlertQueue> createState() => _AlertQueueState();
}

class _AlertQueueState extends State<AlertQueue> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final idx = <QItem, int>{for (var i = 0; i < widget.items.length; i++) widget.items[i]: i};
    final list = List<QItem>.of(widget.items)
      ..sort((a, b) {
        final c = a.sev.index.compareTo(b.sev.index);
        return c != 0 ? c : (idx[a] ?? 0).compareTo(idx[b] ?? 0);
      });
    if (list.isEmpty) return const SizedBox.shrink();
    final n = <Sev, int>{Sev.critical: 0, Sev.warning: 0, Sev.info: 0};
    for (final q in list) {
      n[q.sev] = (n[q.sev] ?? 0) + 1;
    }
    final vis = _all ? list : list.take(widget.shown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
          child: Row(
            children: <Widget>[
              Text('طابور التنبيهات', style: tx(16, w: FontWeight.w700)),
              const SizedBox(width: 8),
              for (final s in Sev.values)
                if ((n[s] ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: _sevColor(s).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: _sevColor(s).withValues(alpha: 0.3))),
                      child: Text('${_sevLabel(s)} ${n[s]}', style: tx(10.5, c: _sevColor(s), w: FontWeight.w600)),
                    ),
                  ),
              const Spacer(),
              if (list.length > widget.shown)
                Pressable(
                  onTap: () => setState(() => _all = !_all),
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: Text(_all ? 'أقل' : 'الكل (${list.length})', style: tx(12.5, c: C.violetL))),
                ),
            ],
          ),
        ),
        for (var i = 0; i < vis.length; i++) Stagger(index: i, step: 45, dy: 12, child: _row(vis[i])),
      ],
    );
  }

  Widget _row(QItem q) {
    final col = _sevColor(q.sev);
    final tinted = q.sev != Sev.info;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: q.onTap,
        scale: 0.985,
        child: Container(
          decoration: BoxDecoration(
            color: tinted ? Color.alphaBlend(col.withValues(alpha: 0.11), C.surface2) : C.surface2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tinted ? col.withValues(alpha: 0.30) : C.line),
          ),
          child: Stack(
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 11, 10, 11),
                child: Row(
                  children: <Widget>[
                    Container(width: 34, height: 34, decoration: BoxDecoration(color: col.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)), child: Icon(q.icon, color: col, size: 19)),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(child: Text(q.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13, w: FontWeight.w600, h: 1.3))),
                              const SizedBox(width: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(color: col.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                                child: Text(_sevLabel(q.sev), style: tx(9.5, c: col, w: FontWeight.w700)),
                              ),
                            ],
                          ),
                          if (q.sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(q.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11, c: C.dim))),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (q.sev == Sev.critical) const PulseDot(color: C.bad, size: 8),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_left_rounded, color: C.faint),
                  ],
                ),
              ),
              PositionedDirectional(start: 0, top: 0, bottom: 0, child: Container(width: 3, decoration: BoxDecoration(color: col, borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(14))))),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────── الخط الزمني ─────────────────────

/// يلفّ عنصر نشاط بخط عمودي ونقطة على جانبه (سجل نشاط مرتّب زمنيًا).
class RailItem extends StatelessWidget {
  const RailItem({super.key, required this.child, this.first = false, this.last = false, this.dot = C.violetL});
  final Widget child;
  final bool first;
  final bool last;
  final Color dot;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      children: <Widget>[
        Positioned.fill(child: CustomPaint(painter: _RailPainter(first: first, last: last, dot: dot, rtl: rtl))),
        Padding(padding: const EdgeInsetsDirectional.only(start: 22), child: child),
      ],
    );
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter({required this.first, required this.last, required this.dot, required this.rtl});
  final bool first;
  final bool last;
  final Color dot;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final x = rtl ? size.width - 7.0 : 7.0;
    const cy = 26.0;
    final line = Paint()
      ..color = C.line
      ..strokeWidth = 2;
    canvas.drawLine(Offset(x, first ? cy : 0), Offset(x, last ? cy : size.height), line);
    canvas.drawCircle(Offset(x, cy), 6, Paint()..color = C.bg);
    canvas.drawCircle(Offset(x, cy), 4.2, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(covariant _RailPainter o) => o.first != first || o.last != last || o.dot != dot || o.rtl != rtl;
}

// ───────────────────── لوحة العمال بالأعمدة ─────────────────────

class _Col {
  const _Col(this.title, this.hint, this.color, this.kinds);
  final String title;
  final String hint;
  final Color color;
  final List<String> kinds;
}

const List<_Col> _cols = <_Col>[
  _Col('في الميدان', 'على الخط أو يتحرك', C.ok, <String>['moving', 'live']),
  _Col('إشارة ضعيفة', 'قديمة أو منقطعة', C.warn, <String>['late', 'lost']),
  _Col('خارج الدوام', 'لم يبدأ أو أنهى', C.dim, <String>['off', 'none']),
];

/// ثلاثة أعمدة (تُمرَّر أفقيًا) تصنّف العمال حسب حالتهم الآن، لكل عامل بطاقة بأرقامه وأزرار اتصال وواتساب.
class WorkersBoard extends StatelessWidget {
  const WorkersBoard({super.key, required this.st, required this.onOpen});
  final AppState st;
  final void Function(OWorker w) onOpen;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.of(context).size.width * 0.8).clamp(250.0, 330.0).toDouble();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (var i = 0; i < _cols.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 10),
            Stagger(index: i, step: 80, dy: 16, child: _column(context, _cols[i], width)),
          ],
        ],
      ),
    );
  }

  Widget _column(BuildContext context, _Col col, double width) {
    final ws = st.workers.where((w) => w.active && col.kinds.contains(st.statusOf(w).kind)).toList();
    return Container(
      width: width,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
            child: Row(
              children: <Widget>[
                Container(width: 8, height: 8, decoration: BoxDecoration(color: col.color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text(col.title, style: tx(14.5, w: FontWeight.w700)), Text(col.hint, style: tx(10.5, c: C.faint))])),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: col.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                  child: Text('${ws.length}', style: tx(12, c: col.color, w: FontWeight.w700)),
                ),
              ],
            ),
          ),
          if (ws.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 22), child: Text('لا أحد هنا الآن', textAlign: TextAlign.center, style: tx(12, c: C.faint)))
          else
            for (final w in ws) _card(context, w),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, OWorker w) {
    final s = st.statusOf(w);
    final l = st.liveOf(w.id);
    final total = st.workerTotalToday(w.id);
    final n = st.workerCountToday(w.id);
    final pct = w.target > 0 ? (total / w.target * 100).round() : -1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () => onOpen(w),
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 46, radius: 15),
                      PositionedDirectional(bottom: -3, end: -3, child: Container(width: 14, height: 14, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle, border: Border.all(color: C.surface2, width: 2.4)))),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14, w: FontWeight.w700)),
                        Text(l != null && s.kind != 'none' ? '${s.label} • ${agoOf(l.ts)}' : s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11, c: C.dim)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  _chip(Icons.receipt_long_rounded, '$n'),
                  _chip(Icons.payments_rounded, money(total)),
                  if (pct >= 0) _chip(Icons.flag_rounded, '$pct%'),
                  if (w.vehicle.isNotEmpty) _chip(Icons.directions_car_rounded, w.vehicle),
                ],
              ),
              const SizedBox(height: 9),
              Row(
                children: <Widget>[
                  _round(Icons.call_rounded, w.phone.isEmpty ? null : () => callPhone(w.phone)),
                  const SizedBox(width: 8),
                  _round(Icons.chat_rounded, w.phone.isEmpty ? null : () => openWhatsapp(w.phone, 'مرحبًا ${w.name}')),
                  const Spacer(),
                  const Icon(Icons.chevron_left_rounded, color: C.faint),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[Icon(icon, size: 13, color: C.dim), const SizedBox(width: 4), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11, w: FontWeight.w600)))]),
    );
  }

  Widget _round(IconData icon, VoidCallback? onTap) {
    return Pressable(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.transparent, shape: BoxShape.circle, border: Border.all(color: C.line)), child: Icon(icon, size: 18, color: C.violetL)),
      ),
    );
  }
}

// ───────────────────── تقدّم العامل ─────────────────────

class WProgress {
  const WProgress(this.pct, this.hasTarget);
  final double pct; // 0..100 (يُقصّ عند 100)
  final bool hasTarget;
}

/// نسبة بلوغ هدف العامل اليوم، أو نسبة تحصيله من مبيعاته إن لم يكن له هدف.
WProgress workerProgress(AppState st, OWorker w) {
  final total = st.workerTotalToday(w.id);
  var paid = 0.0;
  for (final x in st.salesToday) {
    if (x.workerId == w.id) paid += x.paid;
  }
  for (final x in st.paysToday) {
    if (x.workerId == w.id) paid += x.amount;
  }
  final has = w.target > 0;
  final v = has ? (total / w.target * 100) : (total <= 0 ? 0.0 : (paid / total * 100));
  return WProgress(v > 100 ? 100.0 : (v < 0 ? 0.0 : v), has);
}
