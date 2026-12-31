import 'package:flutter/material.dart';

import 'fx.dart';
import 'club_screen.dart';
import 'ctx.dart';
import 'haptics.dart';
import 'home.dart' show pushScreen;
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _footer;
  late final TextEditingController _rc;
  late final TextEditingController _nif;
  late final TextEditingController _nis;
  late final TextEditingController _ai;
  late final TextEditingController _tva;
  late final TextEditingController _terms;
  late final TextEditingController _rib;
  late final TextEditingController _cur;
  late final TextEditingController _orderMin;
  late final TextEditingController _shopUrl;
  bool _priceEdit = true;
  bool _workerDelete = true;
  bool _busy = false;
  bool _loadingCommunes = false;

  @override
  void initState() {
    super.initState();
    final s = Ctx.read(context).settings;
    final b = s['business'] is Map ? Map<String, dynamic>.from(s['business'] as Map) : <String, dynamic>{};
    _name = TextEditingController(text: toS(b['name']));
    _phone = TextEditingController(text: toS(b['phone']));
    _address = TextEditingController(text: toS(b['address']));
    _footer = TextEditingController(text: toS(b['footer']));
    _rc = TextEditingController(text: toS(b['rc']));
    _nif = TextEditingController(text: toS(b['nif']));
    _nis = TextEditingController(text: toS(b['nis']));
    _ai = TextEditingController(text: toS(b['ai']));
    _tva = TextEditingController(text: toS(s['tvaRate']).isEmpty ? '19' : qtyStr(toD(s['tvaRate'])));
    _terms = TextEditingController(text: toS(s['invoiceTerms']));
    _rib = TextEditingController(text: toS(s['invoiceRib']));
    _cur = TextEditingController(text: toS(s['currency']).isEmpty ? 'دج' : toS(s['currency']));
    _orderMin = TextEditingController(text: toD(s['orderMin']) > 0 ? qtyStr(toD(s['orderMin'])) : '');
    _shopUrl = TextEditingController(text: toS(s['shopUrl']));
    _priceEdit = s['workerPriceEdit'] != false;
    _workerDelete = s['workerDelete'] != false;
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_name, _phone, _address, _footer, _cur, _rc, _nif, _nis, _ai, _tva, _terms, _rib, _orderMin, _shopUrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final st = Ctx.of(context).st;
    setState(() => _busy = true);
    try {
      final next = <String, dynamic>{
        ...st.settings,
        'currency': _cur.text.trim().isEmpty ? 'دج' : _cur.text.trim(),
        'workerPriceEdit': _priceEdit,
        'workerDelete': _workerDelete,
        'tvaRate': _tva.text.trim().isEmpty ? 19 : parseNum(_tva.text).clamp(0, 100),
        'invoiceTerms': _terms.text.trim(),
        'invoiceRib': _rib.text.trim(),
        'orderMin': parseNum(_orderMin.text) < 0 ? 0 : parseNum(_orderMin.text),
        'shopUrl': _shopUrl.text.trim(),
        'business': <String, dynamic>{
          'name': _name.text.trim(),
          'phone': _phone.text.trim(),
          'address': _address.text.trim(),
          'footer': _footer.text.trim(),
          'rc': _rc.text.trim(),
          'nif': _nif.text.trim(),
          'nis': _nis.text.trim(),
          'ai': _ai.text.trim(),
        },
      };
      await st.saveSettings(next);
      Hx.heartbeat();
      if (mounted) toast(context, 'تم الحفظ — يصل للعمال عند مزامنتهم');
    } catch (e) {
      Hx.warn();
      if (mounted) toast(context, errText(e), bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reloadCommunes() async {
    final st = Ctx.of(context).st;
    setState(() => _loadingCommunes = true);
    await st.disk.delete('communes');
    await st.communes.load(st.disk);
    if (!mounted) return;
    setState(() => _loadingCommunes = false);
    toast(context, st.communes.status == 'ready' ? 'تم تحميل ${st.communes.list.length} بلدية' : 'تعذّر التحميل. تحقق من الإنترنت', bad: st.communes.status != 'ready');
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ScreenFrame(
      st: st,
      title: 'الإعدادات',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: <Widget>[
          const SoundSettingsCard(),
          Pressable(
            onTap: () {
              Hx.tap();
              pushScreen(context, const ClubScreen());
            },
            child: GlassBox(
              tint: C.lime,
              radius: 22,
              child: Row(
                children: <Widget>[
                  const Icon(Icons.workspace_premium_rounded, color: C.lime, size: 28),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[Text('نادي الشركاء والمكافآت', style: tx(15, w: FontWeight.w700)), Text(toS(st.settings['loyalty'] is Map ? (st.settings['loyalty'] as Map)['on'] : '') == 'true' ? 'مفعّل — اضغط لتعديل المستويات والمكافآت' : 'مستويات وخصومات وهدايا حسب مشتريات كل محل', style: tx(12, c: C.dim))])),
                  const Icon(Icons.chevron_left_rounded, color: C.faint),
                ],
              ),
            ),
          ),
          const SectionTitle('بيانات شركتك (تظهر على وصل العامل)'),
          Field(ctl: _name, label: 'اسم الشركة', icon: Icons.business_rounded),
          Field(ctl: _phone, label: 'الهاتف', icon: Icons.call_rounded, phone: true, ltr: true),
          Field(ctl: _address, label: 'العنوان', icon: Icons.place_rounded),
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
          Field(ctl: _footer, label: 'عبارة أسفل الوصل (مثل: شكرًا لتعاملكم)', icon: Icons.format_quote_rounded),
          const SectionTitle('الفواتير والضريبة'),
          Field(ctl: _tva, label: 'نسبة TVA الافتراضية %', icon: Icons.percent_rounded, number: true, ltr: true, hint: '19 للنسبة العادية. تُغيَّر لكل منتج من صفحته'),
          Field(ctl: _terms, label: 'شروط الدفع (تظهر على الفاتورة)', icon: Icons.gavel_rounded, lines: 2),
          Field(ctl: _rib, label: 'الحساب البنكي RIB (اختياري)', icon: Icons.account_balance_rounded, ltr: true),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('الأسعار المسجّلة في التطبيق تُعدّ شاملة الضريبة (TTC). الفاتورة تفصل الضريبة منها دون تغيير أي مبلغ في حساب العميل.', style: tx(11.5, c: C.dim, h: 1.5)),
          ),
          Field(ctl: _cur, label: 'العملة', icon: Icons.payments_rounded),
          Field(ctl: _orderMin, label: 'أدنى مبلغ للطلب عن بُعد (اختياري)', icon: Icons.shopping_basket_rounded, number: true, ltr: true, hint: '0 = بلا حدّ أدنى'),
          Field(ctl: _shopUrl, label: 'رابط صفحة الطلب (QR)', icon: Icons.qr_code_2_rounded, ltr: true, hint: 'اتركه فارغًا لاستعمال الرابط الافتراضي'),
          FxSwitchTile(
            value: _priceEdit,
            onChanged: (v) => setState(() => _priceEdit = v),
            contentPadding: EdgeInsets.zero,
            title: Text('يسمح للعامل بتعديل السعر عند البيع', style: tx(14.5)),
          ),
          FxSwitchTile(
            value: _workerDelete,
            onChanged: (v) => setState(() => _workerDelete = v),
            contentPadding: EdgeInsets.zero,
            title: Text('يسمح للعامل بحذف عملياته (خلال 24 ساعة)', style: tx(14.5)),
            subtitle: Text('عند حذفه لعملية يصلك تنبيه ويمكنك استرجاعها', style: tx(11.5, c: C.dim)),
          ),
          const SizedBox(height: 10),
          BigButton(icon: Icons.check_rounded, label: 'حفظ الإعدادات', busy: _busy, onTap: _save),
          const SectionTitle('الخريطة'),
          GlassBox(
            radius: 20,
            child: Row(
              children: <Widget>[
                Icon(st.communes.status == 'ready' ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: st.communes.status == 'ready' ? C.ok : C.warn),
                const SizedBox(width: 10),
                Expanded(child: Text(st.communes.status == 'ready' ? 'حدود ${st.communes.list.length} بلدية محمّلة' : (st.communes.status == 'loading' ? 'جارٍ التحميل…' : 'حدود البلديات غير محمّلة'), style: tx(13.5))),
                TextButton(onPressed: _loadingCommunes ? null : _reloadCommunes, child: Text(_loadingCommunes ? '…' : 'إعادة التحميل', style: tx(13, c: C.violetL))),
              ],
            ),
          ),
          const SectionTitle('الحساب'),
          GlassBox(
            radius: 20,
            child: Row(
              children: <Widget>[
                const Icon(Icons.alternate_email_rounded, color: C.violetL),
                const SizedBox(width: 10),
                Expanded(child: Directionality(textDirection: TextDirection.ltr, child: Text(st.email.isEmpty ? 'حساب المالك' : st.email, style: tx(13.5)))),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Pressable(
            onTap: () async {
              final ok = await confirmBox(context, 'تسجيل الخروج؟', 'تُمسح البيانات المخزّنة على هذا الهاتف وتعود بالدخول من جديد. لا يُحذف شيء من السحابة.', ok: 'خروج', danger: true);
              if (!ok) return;
              await st.signOut();
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            },
            child: Center(child: Padding(padding: const EdgeInsets.all(10), child: Text('تسجيل الخروج', style: tx(14, c: C.bad)))),
          ),
        ],
      ),
    );
  }
}
