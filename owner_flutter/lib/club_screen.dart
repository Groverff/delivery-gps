import 'package:flutter/material.dart';

import 'fx.dart';
import 'ctx.dart';
import 'haptics.dart';
import 'home.dart' show pushScreen;
import 'launch.dart';
import 'omodels.dart';
import 'qr_screen.dart' show shopLink;
import 'shops_screen.dart' show ShopScreen;
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

int _int(dynamic v) => toD(v).round();

String voucherTitle(Map<String, dynamic> v) {
  if (toS(v['kind']) == 'pct') return 'خصم ${qtyStr(toD(v['value']))}%';
  final l = toS(v['label']);
  return l.isEmpty ? 'هدية' : 'هدية: $l';
}

// ───────────────────────── قواعد نادي الشركاء ─────────────────────────

class _TierRow {
  _TierRow(String nameText, String minText)
      : name = TextEditingController(text: nameText),
        min = TextEditingController(text: minText);
  final TextEditingController name;
  final TextEditingController min;
  void dispose() {
    name.dispose();
    min.dispose();
  }
}

class _RewRow {
  _RewRow({required this.kind, String atText = '', String valueText = '', String labelText = '', String daysText = '30'})
      : at = TextEditingController(text: atText),
        value = TextEditingController(text: valueText),
        label = TextEditingController(text: labelText),
        days = TextEditingController(text: daysText);
  String kind; // pct | gift
  final TextEditingController at;
  final TextEditingController value;
  final TextEditingController label;
  final TextEditingController days;
  void dispose() {
    at.dispose();
    value.dispose();
    label.dispose();
    days.dispose();
  }
}

class ClubScreen extends StatefulWidget {
  const ClubScreen({super.key});
  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  bool _on = false;
  bool _busy = false;
  final List<_TierRow> _tiers = <_TierRow>[];
  final List<_RewRow> _rews = <_RewRow>[];

  @override
  void initState() {
    super.initState();
    final s = Ctx.read(context).settings;
    final l = s['loyalty'] is Map ? Map<String, dynamic>.from(s['loyalty'] as Map) : <String, dynamic>{};
    _on = l['on'] == true;
    if (l['tiers'] is List) {
      for (final t in l['tiers'] as List) {
        if (t is Map) _tiers.add(_TierRow(toS(t['name']), qtyStr(toD(t['min']))));
      }
    }
    if (l['rewards'] is List) {
      for (final r in l['rewards'] as List) {
        if (r is Map) {
          final d = toD(r['days']);
          _rews.add(_RewRow(
            kind: toS(r['kind']) == 'gift' ? 'gift' : 'pct',
            atText: qtyStr(toD(r['at'])),
            valueText: toD(r['value']) > 0 ? qtyStr(toD(r['value'])) : '',
            labelText: toS(r['label']),
            daysText: qtyStr(d > 0 ? d : 30),
          ));
        }
      }
    }
    if (_tiers.isEmpty && _rews.isEmpty) _fillPreset();
  }

  @override
  void dispose() {
    for (final t in _tiers) {
      t.dispose();
    }
    for (final r in _rews) {
      r.dispose();
    }
    super.dispose();
  }

  void _fillPreset() {
    for (final t in _tiers) {
      t.dispose();
    }
    for (final r in _rews) {
      r.dispose();
    }
    _tiers
      ..clear()
      ..addAll(<_TierRow>[_TierRow('برونزي', '0'), _TierRow('فضي', '50000'), _TierRow('ذهبي', '150000'), _TierRow('بلاتيني', '400000')]);
    _rews
      ..clear()
      ..addAll(<_RewRow>[
        _RewRow(kind: 'pct', atText: '50000', valueText: '3', labelText: 'خصم 3% على طلبك القادم', daysText: '30'),
        _RewRow(kind: 'pct', atText: '150000', valueText: '5', labelText: 'خصم 5% على طلبك القادم', daysText: '30'),
        _RewRow(kind: 'gift', atText: '400000', labelText: 'هدية مميّزة من الموزّع', daysText: '45'),
      ]);
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    final tiers = <Map<String, dynamic>>[];
    for (final t in _tiers) {
      final n = t.name.text.trim();
      if (n.isEmpty) {
        toast(context, 'اكتب اسمًا لكل مستوى أو احذف السطر الفارغ', bad: true);
        return;
      }
      tiers.add(<String, dynamic>{'name': n, 'min': parseNum(t.min.text).clamp(0, 1e12)});
    }
    final rews = <Map<String, dynamic>>[];
    var i = 0;
    for (final r in _rews) {
      i++;
      final at = parseNum(r.at.text);
      if (at <= 0) {
        toast(context, 'المكافأة $i: اكتب مبلغ المشتريات الذي تُمنح عنده', bad: true);
        return;
      }
      final days = parseNum(r.days.text).round().clamp(1, 120).toInt();
      final label = r.label.text.trim();
      if (r.kind == 'pct') {
        final v = parseNum(r.value.text);
        if (v <= 0 || v > 50) {
          toast(context, 'المكافأة $i: نسبة الخصم بين 1 و50', bad: true);
          return;
        }
        rews.add(<String, dynamic>{'id': 'r$i', 'at': at, 'kind': 'pct', 'value': v, 'label': label, 'days': days});
      } else {
        if (label.isEmpty) {
          toast(context, 'المكافأة $i: اكتب اسم الهدية', bad: true);
          return;
        }
        rews.add(<String, dynamic>{'id': 'r$i', 'at': at, 'kind': 'gift', 'label': label, 'days': days});
      }
    }
    if (_on && rews.isEmpty) {
      toast(context, 'أضف مكافأة واحدة على الأقل أو أوقف النادي', bad: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await st.saveSettings(<String, dynamic>{
        ...st.settings,
        'loyalty': <String, dynamic>{'on': _on, 'tiers': tiers, 'rewards': rews},
      });
      Hx.heartbeat();
      if (mounted) {
        showSuccessBurst(context, label: 'تم الحفظ', sound: false);
        toast(context, _on ? 'تم حفظ قواعد النادي وتفعيله' : 'تم الحفظ (النادي متوقف)');
      }
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tierRow(int i) {
    final t = _tiers[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 5, child: Field(ctl: t.name, label: 'اسم المستوى', icon: Icons.workspace_premium_rounded)),
          const SizedBox(width: 8),
          Expanded(flex: 5, child: Field(ctl: t.min, label: 'من مشتريات', number: true, ltr: true)),
          IconButton(
            onPressed: () {
              Hx.tap();
              setState(() => _tiers.removeAt(i).dispose());
            },
            icon: const Icon(Icons.close_rounded, color: C.bad, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _rewCard(int i) {
    final r = _rews[i];
    final pct = r.kind == 'pct';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassBox(
        radius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('مكافأة ${i + 1}', style: tx(13.5, w: FontWeight.w700)),
                const Spacer(),
                Chip2(label: 'خصم %', on: pct, icon: Icons.percent_rounded, onTap: () => setState(() => r.kind = 'pct')),
                Chip2(label: 'هدية', on: !pct, icon: Icons.card_giftcard_rounded, onTap: () => setState(() => r.kind = 'gift')),
                IconButton(
                  onPressed: () {
                    Hx.tap();
                    setState(() => _rews.removeAt(i).dispose());
                  },
                  icon: const Icon(Icons.close_rounded, color: C.bad, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Field(ctl: r.at, label: 'تُمنح عند مشتريات الشهر', icon: Icons.flag_rounded, number: true, ltr: true),
            if (pct) Field(ctl: r.value, label: 'نسبة الخصم % (حتى 50)', icon: Icons.percent_rounded, number: true, ltr: true),
            Field(ctl: r.label, label: pct ? 'وصف (اختياري)' : 'اسم الهدية', icon: Icons.edit_note_rounded),
            Field(ctl: r.days, label: 'صلاحية القسيمة بالأيام', icon: Icons.timer_outlined, number: true, ltr: true),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: 'نادي الشركاء',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: <Widget>[
          GlassBox(
            tint: C.lime,
            radius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[const Icon(Icons.workspace_premium_rounded, color: C.lime, size: 24), const SizedBox(width: 8), Text('كيف يعمل؟', style: tx(15, w: FontWeight.w700))]),
                const SizedBox(height: 8),
                Text(
                  'تُجمع مشتريات كل محل من وصولاته خلال الشهر الجاري (بتوقيت الجزائر) ويبدأ العدّ من جديد كل شهر. عند بلوغ المحل مبلغًا حدّدته تصدر له قسيمة تلقائيًا ويراها في «حسابي» ويستعملها في طلبه عن بُعد: خصم بنسبة على الأسعار، أو هدية تظهر لعاملك مع الطلب.',
                  style: tx(12.5, c: C.dim, h: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FxSwitchTile(
            value: _on,
            onChanged: (v) {
              Hx.tap();
              setState(() => _on = v);
            },
            contentPadding: EdgeInsets.zero,
            title: Text('تفعيل نادي الشركاء', style: tx(15, w: FontWeight.w600)),
            subtitle: Text(_on ? 'يعمل الآن لكل المحلات' : 'متوقف: لا تظهر مستويات ولا تُصدر قسائم جديدة', style: tx(11.5, c: C.dim)),
          ),
          SectionTitle('المستويات (حسب مشتريات الشهر)', trailing: GestureDetector(onTap: () => setState(_fillPreset), child: Text('قالب جاهز', style: tx(12.5, c: C.violetL)))),
          for (var i = 0; i < _tiers.length; i++) _tierRow(i),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _tiers.add(_TierRow('', ''))),
              icon: const Icon(Icons.add_rounded, size: 18, color: C.violetL),
              label: Text('إضافة مستوى', style: tx(13, c: C.violetL)),
            ),
          ),
          const SectionTitle('المكافآت'),
          for (var i = 0; i < _rews.length; i++) _rewCard(i),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _rews.add(_RewRow(kind: 'pct'))),
              icon: const Icon(Icons.add_rounded, size: 18, color: C.violetL),
              label: Text('إضافة مكافأة', style: tx(13, c: C.violetL)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 14),
            child: Text('المبالغ بعملة التطبيق (${st.currency}). عدّل أرقام القالب حسب حجم عملائك.', style: tx(11.5, c: C.faint, h: 1.5)),
          ),
          BigButton(icon: Icons.check_rounded, label: 'حفظ قواعد النادي', busy: _busy, onTap: _save),
        ],
      ),
    );
  }
}

// ───────────────────────── قسم النادي داخل صفحة المحل ─────────────────────────

class ShopClubSection extends StatefulWidget {
  const ShopClubSection({super.key, required this.shop, required this.st});
  final OShop shop;
  final AppState st;
  @override
  State<ShopClubSection> createState() => _ShopClubSectionState();
}

class _ShopClubSectionState extends State<ShopClubSection> {
  Map<String, dynamic>? _d;
  String _err = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final d = await widget.st.shopClub(widget.shop.id);
      if (!mounted) return;
      setState(() {
        _d = d;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final m = e.toString().toLowerCase();
      setState(() {
        _loading = false;
        _err = (m.contains('o_shop_club') || m.contains('could not find') || m.contains('schema cache')) ? 'شغّل ملف migrate-010-partner.sql مرة واحدة في Supabase لتفعيل بطاقة الشريك' : errText(e);
      });
    }
  }

  Future<void> _run(Future<void> Function() f, String ok) async {
    try {
      await f();
      Hx.heartbeat();
      if (mounted) toast(context, ok);
      await _load();
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Future<void> _grant() async {
    var kind = 'pct';
    final val = TextEditingController(text: '5');
    final label = TextEditingController();
    final days = TextEditingController(text: '30');
    final r = await showSheet<bool>(context, (ctx) {
      return StatefulBuilder(builder: (ctx, setS) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('منح مكافأة لـ ${widget.shop.name}', textAlign: TextAlign.center, style: tx(17, w: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              Chip2(label: 'خصم %', on: kind == 'pct', icon: Icons.percent_rounded, onTap: () => setS(() => kind = 'pct')),
              Chip2(label: 'هدية', on: kind == 'gift', icon: Icons.card_giftcard_rounded, onTap: () => setS(() => kind = 'gift')),
            ]),
            const SizedBox(height: 10),
            if (kind == 'pct') Field(ctl: val, label: 'نسبة الخصم % (حتى 50)', icon: Icons.percent_rounded, number: true, ltr: true),
            Field(ctl: label, label: kind == 'pct' ? 'وصف (اختياري)' : 'اسم الهدية', icon: Icons.edit_note_rounded),
            Field(ctl: days, label: 'الصلاحية بالأيام', icon: Icons.timer_outlined, number: true, ltr: true),
            BigButton(
              icon: Icons.card_giftcard_rounded,
              label: 'منح القسيمة',
              onTap: () {
                if (kind == 'pct') {
                  final v = parseNum(val.text);
                  if (v <= 0 || v > 50) {
                    toast(ctx, 'نسبة الخصم بين 1 و50', bad: true);
                    return;
                  }
                } else if (label.text.trim().isEmpty) {
                  toast(ctx, 'اكتب اسم الهدية', bad: true);
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
            ),
          ],
        );
      });
    });
    final k = kind;
    final v = parseNum(val.text);
    final l = label.text.trim();
    final dd = parseNum(days.text).round().clamp(1, 180).toInt();
    val.dispose();
    label.dispose();
    days.dispose();
    if (r != true || !mounted) return;
    await _run(() => widget.st.grantVoucher(widget.shop.id, k, k == 'pct' ? v : 0, l, dd), 'تم منح القسيمة');
  }

  Future<void> _setPin() async {
    final pin = TextEditingController();
    final r = await showSheet<bool>(context, (ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('رقم سري لـ ${widget.shop.name}', textAlign: TextAlign.center, style: tx(17, w: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('من 4 إلى 6 أرقام. يُنهي كل جلسات المحل الحالية. أعطه الرقم شفهيًا ليغيّره لاحقًا بنفسه عبر طلبك إعادة التعيين.', textAlign: TextAlign.center, style: tx(12, c: C.dim, h: 1.5)),
          const SizedBox(height: 12),
          Field(ctl: pin, label: 'الرقم السري', icon: Icons.pin_rounded, number: true, ltr: true),
          BigButton(
            icon: Icons.lock_rounded,
            label: 'حفظ الرقم',
            onTap: () {
              final p = normDigits(pin.text).trim();
              if (!RegExp(r'^[0-9]{4,6}$').hasMatch(p)) {
                toast(ctx, 'الرقم السري من 4 إلى 6 أرقام', bad: true);
                return;
              }
              Navigator.of(ctx).pop(true);
            },
          ),
        ],
      );
    });
    final p = normDigits(pin.text).trim();
    pin.dispose();
    if (r != true || !mounted) return;
    await _run(() => widget.st.setShopPin(widget.shop.id, p), 'تم ضبط الرقم السري');
  }

  Future<void> _clearPin() async {
    final ok = await confirmBox(context, 'حذف الرقم السري؟', 'يُنهي جلسات المحل، وعند دخوله «حسابي» سيُنشئ رقمًا جديدًا بآخر 4 أرقام من هاتفه.', ok: 'حذف', danger: true);
    if (!ok || !mounted) return;
    await _run(() => widget.st.setShopPin(widget.shop.id, null), 'تم حذف الرقم السري');
  }

  Future<void> _sendLink() async {
    try {
      final code = await widget.st.shopCode(widget.shop.id);
      if (code.isEmpty) return;
      final name = widget.shop.owner.isEmpty ? widget.shop.name : widget.shop.owner;
      final ok = await openWhatsapp(widget.shop.phone, 'مرحبًا $name، هذه صفحتك الخاصة عندنا: وصولاتك ورصيدك ومكافآتك وطلب بضاعتك بدون تنقّل: ${shopLink(widget.st, code)}');
      if (!ok && mounted) toast(context, 'تعذّر فتح واتساب', bad: true);
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  Widget _voucherRow(Map<String, dynamic> v) {
    final status = toS(v['status']);
    final exp = _int(v['exp']);
    final live = status == 'active';
    final Color c = live ? C.lime : (status == 'reserved' ? C.purple : C.faint);
    final label = status == 'active'
        ? 'نشطة • تنتهي ${dayKeyOf(exp)}'
        : status == 'reserved'
            ? 'محجوزة لطلب ${toS(v['orderNo'])}'
            : status == 'used'
                ? 'استُعملت'
                : status == 'void'
                    ? 'أُلغيت'
                    : 'انتهت';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Icon(toS(v['kind']) == 'pct' ? Icons.percent_rounded : Icons.card_giftcard_rounded, color: c, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(voucherTitle(v) + (v['auto'] == true ? '' : ' • يدوية'), style: tx(13.5, w: FontWeight.w600, c: live ? C.text : C.dim)),
                Text(label, style: tx(11, c: C.dim)),
              ],
            ),
          ),
          if (live)
            TextButton(
              onPressed: () => _run(() => widget.st.voidVoucher(toS(v['id'])), 'أُلغيت القسيمة'),
              child: Text('إلغاء', style: tx(12, c: C.bad)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final d = _d;
    final club = d != null && d['club'] is Map ? Map<String, dynamic>.from(d['club'] as Map) : <String, dynamic>{};
    final tier = club['tier'] is Map ? Map<String, dynamic>.from(club['tier'] as Map) : null;
    final next = club['next'] is Map ? Map<String, dynamic>.from(club['next'] as Map) : null;
    final cad = d != null && d['cadence'] is Map ? Map<String, dynamic>.from(d['cadence'] as Map) : <String, dynamic>{};
    final vs = d != null && d['vouchers'] is List ? (d['vouchers'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
    final hasPin = d != null && d['pin'] == true;
    final sessions = d == null ? 0 : _int(d['sessions']);
    final on = club['on'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionTitle('بطاقة الشريك', trailing: GestureDetector(onTap: _loading ? null : _load, child: const Icon(Icons.refresh_rounded, size: 18, color: C.violetL))),
        if (_loading)
          const Padding(padding: EdgeInsets.all(18), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.lime))))
        else if (_err.isNotEmpty)
          GlassBox(tint: C.warn, radius: 16, child: Row(children: <Widget>[const Icon(Icons.info_outline_rounded, color: C.warn, size: 20), const SizedBox(width: 8), Expanded(child: Text(_err, style: tx(12.5, h: 1.45)))]))
        else
          GlassBox(
            radius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (on) ...<Widget>[
                  Row(children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: C.lime.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.lime.withValues(alpha: 0.4))),
                      child: Text(tier == null ? 'عضو جديد' : toS(tier['name']), style: tx(14, w: FontWeight.w800, c: C.lime)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text('مشتريات الشهر ${money(toD(club['spent']))} ${st.currency}', style: tx(13, c: C.dim))),
                  ]),
                  if (next != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('بقي ${money(toD(next['left']))} ${st.currency} للوصول إلى «${toS(next['name'])}»', style: tx(12, c: C.dim))),
                ] else
                  Text('نادي الشركاء متوقف. فعّله من الإعدادات ليحصل المحل على مستويات ومكافآت.', style: tx(12.5, c: C.dim, h: 1.5)),
                if (_int(cad['n']) > 0) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(children: <Widget>[
                    Icon(cad['due'] == true ? Icons.notifications_active_rounded : Icons.event_repeat_rounded, size: 17, color: cad['due'] == true ? C.warn : C.dim),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cad['gap'] == null
                            ? 'اشترى في ${_int(cad['n'])} أيام مختلفة'
                            : 'يشتري تقريبًا كل ${qtyStr(toD(cad['gap']))} يومًا • آخر شراء قبل ${_int(cad['since'])} يومًا${cad['due'] == true ? ' — حان وقت تذكيره' : ''}',
                        style: tx(12, c: cad['due'] == true ? C.warn : C.dim, h: 1.45),
                      ),
                    ),
                  ]),
                ],
                if (vs.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Text('القسائم', style: tx(12.5, c: C.dim, w: FontWeight.w600)),
                  const SizedBox(height: 6),
                  for (final v in vs.take(8)) _voucherRow(v),
                ],
                const SizedBox(height: 10),
                Row(children: <Widget>[
                  Expanded(child: _smallBtn(Icons.card_giftcard_rounded, 'منح مكافأة', _grant)),
                  const SizedBox(width: 8),
                  Expanded(child: _smallBtn(Icons.chat_rounded, 'أرسل له صفحته', widget.shop.phone.isEmpty ? null : _sendLink)),
                ]),
                const SizedBox(height: 8),
                Row(children: <Widget>[
                  const Icon(Icons.lock_rounded, size: 16, color: C.dim),
                  const SizedBox(width: 6),
                  Expanded(child: Text(hasPin ? 'له رقم سري${sessions > 0 ? ' • $sessions جلسة مفتوحة' : ''}' : 'لم ينشئ رقمًا سريًا بعد', style: tx(12, c: C.dim))),
                ]),
                const SizedBox(height: 8),
                Row(children: <Widget>[
                  Expanded(child: _smallBtn(Icons.pin_rounded, hasPin ? 'إعادة تعيين الرقم' : 'تعيين رقم له', _setPin)),
                  if (hasPin) ...<Widget>[const SizedBox(width: 8), Expanded(child: _smallBtn(Icons.lock_reset_rounded, 'حذف الرقم', _clearPin))],
                ]),
              ],
            ),
          ),
      ],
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
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[Icon(icon, size: 17, color: C.violetL), const SizedBox(width: 6), Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: tx(12.5)))]),
        ),
      ),
    );
  }
}

// ───────────────────────── محلات حان وقت تذكيرها ─────────────────────────

class DueShopsScreen extends StatelessWidget {
  const DueShopsScreen({super.key});

  Future<void> _remind(BuildContext context, AppState st, OShop s, DueShop d) async {
    try {
      final code = await st.shopCode(s.id);
      final name = s.owner.isEmpty ? s.name : s.owner;
      final link = code.isEmpty ? '' : ' اطلبوا من هنا: ${shopLink(st, code)}';
      final ok = await openWhatsapp(s.phone, 'مرحبًا $name، مرّت ${d.since} أيام على آخر طلب لكم. هل تحتاجون بضاعة جديدة؟$link');
      if (!ok && context.mounted) toast(context, 'تعذّر فتح واتساب', bad: true);
    } catch (e) {
      if (context.mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: 'محلات حان وقت تذكيرها',
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final rows = <Widget>[];
          for (final d in st.dueShops) {
            final s = st.shopById(d.shopId);
            if (s == null) continue;
            rows.add(Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SwipeReveal(
                radius: 20,
                actions: s.phone.isEmpty
                    ? const <SwipeAction>[]
                    : <SwipeAction>[
                        SwipeAction(Icons.chat_rounded, 'واتساب', C.ok, () => _remind(context, st, s, d)),
                        SwipeAction(Icons.call_rounded, 'اتصال', C.info, () => callPhone(s.phone)),
                      ],
                child: GlassBox(
                radius: 20,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Pressable(
                      onTap: () => pushScreen(context, ShopScreen(id: s.id)),
                      child: Row(children: <Widget>[
                        const Icon(Icons.notifications_active_rounded, color: C.warn, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(st.placeName(s), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w700)),
                              Text('يشتري كل ~${qtyStr(d.gap)} يومًا • آخر شراء قبل ${d.since} يومًا', style: tx(11.5, c: C.dim)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Row(children: <Widget>[
                      Expanded(
                        child: _DueBtn(icon: Icons.chat_rounded, label: 'ذكّره بواتساب', onTap: s.phone.isEmpty ? null : () => _remind(context, st, s, d)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _DueBtn(icon: Icons.call_rounded, label: 'اتصال', onTap: s.phone.isEmpty ? null : () => callPhone(s.phone))),
                    ]),
                  ],
                ),
              ),
              ),
            ));
          }
          if (rows.isEmpty) {
            return const EmptyState(icon: Icons.event_available_rounded, title: 'لا أحد متأخر عن عادته', hint: 'تظهر هنا المحلات التي مرّ على آخر طلب لها وقت أطول من وتيرتها المعتادة.');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 10), child: Text('نتعلّم وتيرة شراء كل محل من وصولاته (3 أيام شراء فأكثر) وننبّهك حين يتأخر عن عادته.', style: tx(12, c: C.dim, h: 1.5))),
              ...rows,
            ],
          );
        },
      ),
    );
  }
}

class _DueBtn extends StatelessWidget {
  const _DueBtn({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap == null
          ? null
          : () {
              Hx.tap();
              onTap!();
            },
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[Icon(icon, size: 17, color: C.violetL), const SizedBox(width: 6), Text(label, style: tx(12.5))]),
        ),
      ),
    );
  }
}

// ───────────────────────── ملاحظات المحلات على الوصولات ─────────────────────────

class IssuesScreen extends StatelessWidget {
  const IssuesScreen({super.key});

  Future<void> _resolve(BuildContext context, AppState st, ShopIssue i) async {
    final reply = TextEditingController();
    final ok = await showSheet<bool>(context, (ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('حلّ ملاحظة الوصل ${i.receiptNo}', textAlign: TextAlign.center, style: tx(17, w: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('«${i.note}»', textAlign: TextAlign.center, style: tx(13, c: C.dim, h: 1.5)),
          const SizedBox(height: 12),
          Field(ctl: reply, label: 'ردّك للمحل (اختياري، يظهر في حسابه)', icon: Icons.reply_rounded, lines: 2),
          BigButton(icon: Icons.check_rounded, label: 'تم الحل', onTap: () => Navigator.of(ctx).pop(true)),
        ],
      );
    });
    final text = reply.text.trim();
    reply.dispose();
    if (ok != true || !context.mounted) return;
    try {
      await st.resolveIssue(i.id, text);
      Hx.heartbeat();
      if (context.mounted) toast(context, 'تم تسجيل الحل وسيراه المحل');
    } catch (e) {
      Hx.warn();
      if (context.mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: 'ملاحظات المحلات',
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          if (st.issues.isEmpty) {
            return const EmptyState(icon: Icons.verified_rounded, title: 'لا توجد ملاحظات مفتوحة', hint: 'حين يكتب محل ملاحظة على وصل (نقص، تلف، سعر…) تظهر هنا لتعالجها.');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              for (final i in st.issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassBox(
                    tint: C.warn,
                    radius: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(children: <Widget>[
                          const Icon(Icons.report_problem_rounded, color: C.warn, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(st.shopById(i.shopId) == null ? 'محل محذوف' : st.placeName(st.shopById(i.shopId)!), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w700))),
                          Text(i.receiptNo, style: tx(12, c: C.dim)),
                        ]),
                        const SizedBox(height: 6),
                        Text(i.note, style: tx(13.5, h: 1.5)),
                        const SizedBox(height: 4),
                        Text('${money(i.total)} ${st.currency} • ${agoOf(i.at > 0 ? i.at : i.ts)}', style: tx(11.5, c: C.dim)),
                        const SizedBox(height: 10),
                        Row(children: <Widget>[
                          Expanded(child: _DueBtn(icon: Icons.check_rounded, label: 'تم الحل', onTap: () => _resolve(context, st, i))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DueBtn(
                              icon: Icons.chat_rounded,
                              label: 'واتساب',
                              onTap: (st.shopById(i.shopId)?.phone ?? '').isEmpty ? null : () => openWhatsapp(st.shopById(i.shopId)!.phone, 'مرحبًا، بخصوص ملاحظتكم على الوصل ${i.receiptNo}: ${i.note}'),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
