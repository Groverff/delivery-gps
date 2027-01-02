import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fx.dart';
import 'cmd.dart';
import 'ctx.dart';
import 'gauges.dart';
import 'haptics.dart';
import 'home.dart';
import 'launch.dart';
import 'map_screen.dart';
import 'omodels.dart';
import 'ops_ui.dart';
import 'photo.dart';
import 'photo_pick.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'van_screen.dart';
import 'widgets.dart';

const List<Color> _kPalette = <Color>[C.glow, C.violetL, C.ok, C.warn, C.pink, C.dim, C.info];

const List<String> kWorkerColors = <String>['#8B5CF6', '#F472B6', '#34D399', '#FBBF24', '#60A5FA', '#FB923C', '#22D3EE', '#F87171'];

// ───────────────────────── بطاقة عامل ─────────────────────────
class WorkerCard extends StatelessWidget {
  const WorkerCard({super.key, required this.w, required this.st});
  final OWorker w;
  final AppState st;

  @override
  Widget build(BuildContext context) {
    final s = st.statusOf(w);
    final l = st.liveOf(w.id);
    final total = st.workerTotalToday(w.id);
    final n = st.workerCountToday(w.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () {
          Hx.light();
          pushScreen(context, WorkerScreen(id: w.id));
        },
        child: GlassBox(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 52, radius: 17),
                  PositionedDirectional(
                    bottom: -3,
                    end: -3,
                    child: Container(width: 15, height: 15, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 2.4))),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(15, w: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: <Widget>[
                      StatusPill(color: s.color, text: s.label),
                      if (l != null && s.kind != 'none') Text(agoOf(l.ts), style: tx(11, c: C.faint)),
                      if (w.active && !st.vansMissing && st.vans.containsKey(w.id) && st.vanKinds(w.id) == 0) const Tag('السيارة فارغة', color: C.warn, icon: Icons.inventory_2_outlined),
                    ]),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(money(total), style: tx(16, w: FontWeight.w700)),
                  Text('$n عملية', style: tx(11, c: C.dim)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── قائمة العمال ─────────────────────────
class WorkersTab extends StatefulWidget {
  const WorkersTab({super.key});

  @override
  State<WorkersTab> createState() => _WorkersTabState();
}

class _WorkersTabState extends State<WorkersTab> {
  static bool _board = false;

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 10, 0),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text('العمال', style: tx(22, w: FontWeight.w700))),
                  topIcon(Icons.person_add_alt_1_rounded, () => pushScreen(context, const WorkerFormScreen())),
                ],
              ),
            ),
            if (st.workers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: SegTabs(labels: const <String>['قائمة', 'لوحة'], icons: const <IconData>[Icons.view_agenda_rounded, Icons.view_column_rounded], index: _board ? 1 : 0, onChanged: (i) => setState(() => _board = i == 1)),
              ),
            Expanded(
              child: st.workers.isEmpty
                  ? EmptyState(icon: Icons.groups_rounded, title: 'لا يوجد عمال بعد', hint: 'أضف عاملًا بصورته واسمه، ثم أعطه رمز الدخول ليربط جهازه.', action: SizedBox(width: 220, child: BigButton(icon: Icons.person_add_rounded, label: 'إضافة عامل', height: 50, onTap: () => pushScreen(context, const WorkerFormScreen()))))
                  : RefreshIndicator(
                      color: C.glow,
                      backgroundColor: C.surface2,
                      onRefresh: () => st.sync(),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(_board ? 0 : 16, 8, _board ? 0 : 16, 120),
                        children: <Widget>[
                          if (_board)
                            WorkersBoard(st: st, onOpen: (w) => pushScreen(context, WorkerScreen(id: w.id)))
                          else
                            for (final w in st.workers) WorkerCard(w: w, st: st),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── صفحة عامل ─────────────────────────
class WorkerScreen extends StatefulWidget {
  const WorkerScreen({super.key, required this.id});
  final String id;

  @override
  State<WorkerScreen> createState() => _WorkerScreenState();
}

class _WorkerScreenState extends State<WorkerScreen> {
  int _tab = 0;
  String get id => widget.id;

  Future<void> _delete(BuildContext context, AppState st, OWorker w) async {
    final ok = await confirmBox(context, 'حذف ${w.name}؟', 'يُخفى العامل من القوائم. مبيعاته السابقة تبقى محفوظة.', ok: 'حذف', danger: true);
    if (!ok || !context.mounted) return;
    try {
      await st.deleteWorker(w.id);
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _rotate(BuildContext context, AppState st, OWorker w) async {
    final ok = await confirmBox(context, 'رمز جديد لـ ${w.name}؟', 'سيفقد جهازه الحالي الربط ويحتاج إدخال الرمز الجديد.', ok: 'إنشاء رمز جديد');
    if (!ok || !context.mounted) return;
    try {
      await st.rotateCode(w.id);
      Hx.heartbeat();
      if (context.mounted) toast(context, 'تم إنشاء رمز جديد');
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
        final w = st.workerById(id);
        if (w == null) {
          return ScreenFrame(st: st, title: 'عامل', child: const EmptyState(icon: Icons.person_off_rounded, title: 'لم يعد هذا العامل موجودًا'));
        }
        final s = st.statusOf(w);
        final l = st.liveOf(w.id);
        final todays = st.salesToday.where((e) => e.workerId == w.id).toList();
        final todayOps = st.ops.where((o) => o.workerId == w.id && dayKeyOf(o.ts) == todayKey()).toList();
        return ScreenFrame(
          st: st,
          title: w.name,
          actions: <Widget>[topIcon(Icons.edit_rounded, () => pushScreen(context, WorkerFormScreen(worker: w)))],
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              Center(child: PhotoThumb(path: w.photo, icon: Icons.person_rounded, color: w.col, size: 110, radius: 34, viewer: true, title: w.name)),
              const SizedBox(height: 12),
              Center(child: Text(w.name, style: tx(21, w: FontWeight.w700))),
              const SizedBox(height: 6),
              Center(child: Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: <Widget>[
                StatusPill(color: s.color, text: s.label),
                if (l != null && s.kind != 'none') Tag('آخر ظهور ${agoOf(l.ts)}', color: C.dim, icon: Icons.schedule_rounded),
                if (w.vehicle.isNotEmpty) Tag(w.vehicle, color: C.violetL, icon: Icons.directions_car_rounded),
                if (!w.active) const Tag('موقوف', color: C.bad),
              ])),
              const SizedBox(height: 14),
              SegTabs(labels: const <String>['نظرة عامة', 'الحمولة', 'العمليات'], icons: const <IconData>[Icons.dashboard_rounded, Icons.inventory_2_rounded, Icons.receipt_long_rounded], index: _tab, onChanged: (i) => setState(() => _tab = i)),
              const SizedBox(height: 14),
              if (_tab == 0) ...<Widget>[
              _gaugesCard(st, w, l, s),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Kpi(icon: Icons.payments_rounded, value: money(st.workerTotalToday(w.id)), caption: 'مبيعات اليوم', color: C.ok),
                const SizedBox(width: 10),
                Kpi(icon: Icons.receipt_long_rounded, value: '${todays.length}', caption: 'عمليات', color: C.violetL),
                if (w.target > 0) ...<Widget>[const SizedBox(width: 10), Kpi(icon: Icons.flag_rounded, value: '${(st.workerTotalToday(w.id) / w.target * 100).round()}%', caption: 'من الهدف', color: C.warn)],
              ]),
              const SizedBox(height: 12),
              GlassBox(
                tint: w.linked ? C.ok : C.warn,
                radius: 22,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(children: <Widget>[
                      Icon(w.linked ? Icons.link_rounded : Icons.link_off_rounded, color: w.linked ? C.ok : C.warn, size: 20),
                      const SizedBox(width: 8),
                      Text(w.linked ? 'الجهاز مربوط' : 'لم يربط جهازه بعد', style: tx(13.5, w: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 10),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Center(child: Text(w.code.isEmpty ? '—' : w.code, style: tx(28, w: FontWeight.w800, ls: 4, c: C.glow))),
                    ),
                    const SizedBox(height: 10),
                    Row(children: <Widget>[
                      Expanded(
                        child: _smallBtn(Icons.copy_rounded, 'نسخ', () {
                          Clipboard.setData(ClipboardData(text: w.code));
                          Hx.tap();
                          toast(context, 'تم نسخ الرمز');
                        }),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _smallBtn(Icons.send_rounded, 'واتساب', () async {
                          final ok = await openWhatsapp(w.phone, 'مرحبًا ${w.name}\nرمز دخولك في تطبيق نبض التوزيع:\n${w.code}');
                          if (!ok && context.mounted) toast(context, 'تعذّر فتح واتساب', bad: true);
                        }),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _smallBtn(Icons.autorenew_rounded, 'رمز جديد', () => _rotate(context, st, w))),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: <Widget>[
                Expanded(child: _smallBtn(Icons.my_location_rounded, 'على الخريطة', l == null ? null : () => pushScreen(context, MapScreen(focusWorker: w.id)))),
                const SizedBox(width: 8),
                Expanded(child: _smallBtn(Icons.call_rounded, 'اتصال', w.phone.isEmpty ? null : () => callPhone(w.phone))),
              ]),
              if (w.communes.isNotEmpty) ...<Widget>[
                const SectionTitle('البلديات المكلّف بها'),
                Wrap(spacing: 8, runSpacing: 8, children: <Widget>[for (final c in w.communes) Tag(st.communes.nameOf(c), color: st.communes.byIdOrNull(c)?.color ?? C.violetL, icon: Icons.place_rounded)]),
              ],
              const SizedBox(height: 18),
              Pressable(
                onTap: () => _delete(context, st, w),
                child: Center(child: Text('حذف العامل', style: tx(13.5, c: C.bad))),
              ),
              ] else if (_tab == 1) ...<Widget>[
              SectionTitle('بضاعة السيارة${st.vanKinds(w.id) > 0 ? ' (${st.vanKinds(w.id)})' : ''}'),
              _vanBox(context, st, w),
              ] else ...<Widget>[
              SectionTitle('عمليات اليوم (${todayOps.length})'),
              if (todayOps.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text('لا عمليات اليوم بعد.', textAlign: TextAlign.center, style: tx(13, c: C.dim))),
              if (todayOps.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text('اضغط على أي عملية لعرض تفاصيلها أو حذفها إن كانت خاطئة.', style: tx(11.5, c: C.faint))),
              for (var i = 0; i < todayOps.take(30).length; i++)
                RailItem(first: i == 0, last: i == todayOps.take(30).length - 1, dot: todayOps[i].isSale ? C.glow : C.ok, child: OpTile(op: todayOps[i], st: st, showWorker: false)),
              ],
            ],
          ),
        );
      },
    );
  }

  /// عدّادان: السرعة الآن (من الموقع الحي) ونسبة الهدف أو التحصيل لهذا العامل اليوم
  Widget _gaugesCard(AppState st, OWorker w, OLive? l, WStatus s) {
    final live = l != null && l.shift && (s.kind == 'moving' || s.kind == 'live');
    final kmh = live ? (l?.speed ?? 0.0) * 3.6 : 0.0;
    final pr = workerProgress(st, w);
    return GlassBox(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          ArcGauge(value: kmh, max: 120, label: 'السرعة', unit: 'كم/س', size: 136, zones: true, needle: true),
          ArcGauge(value: pr.pct, max: 100, label: pr.hasTarget ? 'من الهدف' : 'نسبة التحصيل', unit: '%', size: 136, color: pr.pct >= 70 ? C.ok : C.warn),
        ],
      ),
    );
  }

  Widget _vanBox(BuildContext context, AppState st, OWorker w) {
    final van = st.vanOf(w.id);
    final rows = van.entries.where((e) => e.value > 0).toList();
    return GlassBox(
      radius: 22,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (st.vansMissing)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: <Widget>[
                const Icon(Icons.info_outline_rounded, color: C.warn, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('شغّل ملفي migrate-005-van.sql ثم migrate-006-vanset.sql مرة واحدة في Supabase.', style: tx(12.5, h: 1.45))),
              ]),
            )
          else if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: <Widget>[
                const Icon(Icons.inventory_2_outlined, color: C.warn, size: 22),
                const SizedBox(width: 8),
                Expanded(child: Text('السيارة فارغة. حدّد الكمية الموجودة من كل منتج ليتمكّن العامل من البيع.', style: tx(13, c: C.dim, h: 1.45))),
              ]),
            )
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LoadBar(segs: <LoadSeg>[for (var i = 0; i < rows.length; i++) LoadSeg(rows[i].value * ((st.productById(rows[i].key)?.price ?? 0) > 0 ? st.productById(rows[i].key)!.price : 1), _kPalette[i % _kPalette.length])]),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CargoGrid(
                slots: <CargoSlot>[
                  for (final e in rows) CargoSlot(name: st.productById(e.key)?.name ?? 'منتج محذوف', qty: e.value, unit: st.productById(e.key)?.unit ?? '', photo: st.productById(e.key)?.photo ?? ''),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('قيمتها بسعر البيع: ${moneyOf(st, st.vanValue(w.id))}', style: tx(11.5, c: C.dim)),
            ),
          ],
          BigButton(icon: Icons.edit_rounded, label: 'تحديد الكميات', height: 50, onTap: st.vansMissing ? null : () => pushScreen(context, VanScreen(workerId: w.id))),
        ],
      ),
    );
  }

  Widget _smallBtn(IconData icon, String label, VoidCallback? onTap) {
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
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[Icon(icon, size: 18, color: C.violetL), const SizedBox(width: 6), Text(label, style: tx(12.5))],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── نموذج عامل ─────────────────────────
class WorkerFormScreen extends StatefulWidget {
  const WorkerFormScreen({super.key, this.worker});
  final OWorker? worker;
  @override
  State<WorkerFormScreen> createState() => _WorkerFormScreenState();
}

class _WorkerFormScreenState extends State<WorkerFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _vehicle;
  late final TextEditingController _target;
  late final TextEditingController _notes;
  late final PhotoDraft _photo;
  late String _color;
  late bool _active;
  late Set<String> _communes;
  late Set<String> _prods;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final w = widget.worker;
    _name = TextEditingController(text: w?.name ?? '');
    _phone = TextEditingController(text: w?.phone ?? '');
    _vehicle = TextEditingController(text: w?.vehicle ?? '');
    _target = TextEditingController(text: (w != null && w.target > 0) ? qtyStr(w.target) : '');
    _notes = TextEditingController(text: w?.notes ?? '');
    _photo = PhotoDraft(w?.photo ?? '');
    _color = w?.color ?? kWorkerColors[DateTime.now().second % kWorkerColors.length];
    _active = w?.active ?? true;
    _communes = <String>{...?w?.communes};
    _prods = <String>{...?w?.products};
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _vehicle.dispose();
    _target.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast(context, 'اكتب اسم العامل', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final id = widget.worker?.id ?? uid('w');
      final path = await commitPhoto(st, _photo, 'workers', id);
      final w = OWorker(
        id: id,
        name: name,
        phone: _phone.text.trim(),
        color: _color,
        vehicle: _vehicle.text.trim(),
        notes: _notes.text.trim(),
        target: parseNum(_target.text),
        active: _active,
        communes: _communes.toList(),
        products: _prods.toList(),
        photo: path,
        raw: widget.worker?.raw ?? kNoRaw,
      );
      await st.saveWorker(w);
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
    final isNew = widget.worker == null;
    return ListenableBuilder(
      listenable: st.communes,
      builder: (context, _) => ScreenFrame(
      st: st,
      title: isNew ? 'عامل جديد' : 'تعديل العامل',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
        children: <Widget>[
          PhotoField(draft: _photo, icon: Icons.person_rounded, color: colorOf(_color), label: 'صورة العامل'),
          const SizedBox(height: 18),
          Field(ctl: _name, label: 'اسم العامل', icon: Icons.badge_rounded),
          Field(ctl: _phone, label: 'الهاتف', icon: Icons.call_rounded, phone: true, ltr: true),
          Field(ctl: _vehicle, label: 'السيارة (اختياري)', icon: Icons.directions_car_rounded),
          Field(ctl: _target, label: 'هدف المبيعات اليومي (اختياري)', icon: Icons.flag_rounded, number: true, ltr: true),
          Text('لون العامل على الخريطة', style: tx(13, c: C.dim)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              for (final c in kWorkerColors)
                Pressable(
                  onTap: () {
                    Hx.tap();
                    setState(() => _color = c);
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: colorOf(c), shape: BoxShape.circle, border: Border.all(color: _color == c ? Colors.white : Colors.transparent, width: 3)),
                    child: _color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                  ),
                ),
            ],
          ),
          const SectionTitle('البلديات المكلّف بها'),
          if (st.communes.list.isEmpty)
            Text(st.communes.status == 'loading' ? 'جارٍ تحميل البلديات…' : 'تعذّر تحميل حدود البلديات (تحتاج إنترنت مرة واحدة).', style: tx(12.5, c: C.dim))
          else
            Wrap(
              spacing: 6,
              runSpacing: 8,
              children: <Widget>[
                for (final c in st.communes.list)
                  Chip2(
                    label: c.ar,
                    on: _communes.contains(c.id),
                    color: c.color,
                    onTap: () => setState(() {
                      if (!_communes.remove(c.id)) _communes.add(c.id);
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Text('العامل يرى محلات هذه البلديات فقط (إضافة إلى محلاته الخاصة).', style: tx(11.5, c: C.faint, h: 1.5)),
          SectionTitle('منتجاته (${_prods.isEmpty ? 'الكل' : _prods.length})'),
          if (st.products.isEmpty)
            Text('أضف منتجات أولًا.', style: tx(12.5, c: C.dim))
          else
            Wrap(
              spacing: 6,
              runSpacing: 8,
              children: <Widget>[
                for (final p in st.products)
                  Chip2(
                    label: p.name,
                    on: _prods.contains(p.id),
                    onTap: () => setState(() {
                      if (!_prods.remove(p.id)) _prods.add(p.id);
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Text('إن لم تحدّد شيئًا يرى العامل كل المنتجات.', style: tx(11.5, c: C.faint)),
          const SizedBox(height: 14),
          Field(ctl: _notes, label: 'ملاحظات', icon: Icons.notes_rounded, lines: 3),
          FxSwitchTile(
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            contentPadding: EdgeInsets.zero,
            title: Text('العامل نشط', style: tx(14.5)),
          ),
          const SizedBox(height: 14),
          BigButton(icon: Icons.check_rounded, label: isNew ? 'إضافة العامل' : 'حفظ', busy: _busy, onTap: _save),
        ],
      ),
    ),
    );
  }
}
