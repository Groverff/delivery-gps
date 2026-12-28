import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'ctx.dart';
import 'dash.dart';
import 'haptics.dart';
import 'launch.dart';
import 'omodels.dart';
import 'pdf_lite.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'home.dart';

/// الرابط الافتراضي لصفحة الطلب (GitHub Pages). يمكن تغييره من الإعدادات.
const String kDefaultShopUrl = 'https://groverff.github.io/delivery-gps/shop/';

String shopBaseUrl(AppState st) {
  var u = toS(st.settings['shopUrl']).trim();
  if (u.isEmpty) u = kDefaultShopUrl;
  final h = u.indexOf('#');
  if (h >= 0) u = u.substring(0, h);
  return u;
}

/// رابط الطلب: بلا رمز = تسجيل محل جديد، ومع رمز = طلب المحل المسجّل
String shopLink(AppState st, [String code = '']) {
  final b = shopBaseUrl(st);
  return code.isEmpty ? b : '$b#$code';
}

Future<Uint8List?> capturePng(GlobalKey key) async {
  final ro = key.currentContext?.findRenderObject();
  if (ro is! RenderRepaintBoundary) return null;
  final img = await ro.toImage(pixelRatio: 3);
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  return d?.buffer.asUint8List();
}

/// ملصق QR أبيض جاهز للطباعة والمشاركة
class QrPoster extends StatelessWidget {
  const QrPoster({super.key, required this.boundaryKey, required this.business, required this.headline, required this.title, required this.data, required this.foot});
  final GlobalKey boundaryKey;
  final String business;
  final String headline;
  final String title;
  final String data;
  final String foot;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0B0B0D);
    return RepaintBoundary(
      key: boundaryKey,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (business.isNotEmpty) Text(business, textAlign: TextAlign.center, style: tx(13, c: const Color(0xFF52525B), w: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(headline, textAlign: TextAlign.center, style: tx(20, c: ink, w: FontWeight.w800, h: 1.3)),
            const SizedBox(height: 4),
            Text(title, textAlign: TextAlign.center, style: tx(15, c: ink, w: FontWeight.w600)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE4E4E7), width: 2)),
              child: QrImageView(
                data: data,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: ink),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(20)),
              child: Text('امسح الرمز بكاميرا هاتفك', style: tx(13.5, c: ink, w: FontWeight.w700)),
            ),
            if (foot.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(foot, textAlign: TextAlign.center, style: tx(12, c: const Color(0xFF52525B))),
            ],
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── مركز رموز QR ─────────────────────────
class QrCenterScreen extends StatefulWidget {
  const QrCenterScreen({super.key});
  @override
  State<QrCenterScreen> createState() => _QrCenterScreenState();
}

class _QrCenterScreenState extends State<QrCenterScreen> {
  final GlobalKey _key = GlobalKey();
  final TextEditingController _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _shareImage(AppState st) async {
    try {
      final png = await capturePng(_key);
      if (png == null) return;
      await shareBytes(png, 'QR-register.png', text: 'سجّل محلّك واطلب بضاعتك: ${shopLink(st)}');
    } catch (e) {
      if (mounted) toast(context, errText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final biz = st.settings['business'] is Map ? toS((st.settings['business'] as Map)['name']) : '';
        final q = _q.text.trim();
        final list = st.shops.where((s) => q.isEmpty || s.name.contains(q) || s.phone.contains(q) || s.owner.contains(q)).toList();
        list.sort((a, b) {
          if (a.pending != b.pending) return a.pending ? -1 : 1;
          return a.name.compareTo(b.name);
        });
        return ScreenFrame(
          st: st,
          title: 'رموز QR للطلب',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              DCard(
                glow: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SectionHead('الرمز العام للمحلات الجديدة', sub: 'ضعه على ملصق أو أرسله: المحل يسجّل نفسه بموقعه تلقائيًا ثم يطلب'),
                    const SizedBox(height: 14),
                    Center(child: QrPoster(boundaryKey: _key, business: biz, headline: 'اطلب بضاعتك بدون تنقّل', title: 'سجّل محلّك واطلب مباشرة', data: shopLink(st), foot: '')),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        Expanded(child: _QrBtn(icon: Icons.image_rounded, label: 'مشاركة الصورة', onTap: () => _shareImage(st))),
                        const SizedBox(width: 8),
                        Expanded(child: _QrBtn(icon: Icons.chat_rounded, label: 'إرسال الرابط', onTap: () => openWhatsapp('', 'سجّل محلّك واطلب بضاعتك مباشرة: ${shopLink(st)}'))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _QrBtn(icon: Icons.open_in_new_rounded, label: 'فتح صفحة الطلب (تجربة)', onTap: () => launchUrl(Uri.parse(shopLink(st)), mode: LaunchMode.externalApplication)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('الرابط: ${shopBaseUrl(st)}\nلتغييره: الإعدادات ▸ رابط صفحة الطلب. الصفحة تُنشر بتشغيل: bash update.sh', textDirection: TextDirection.ltr, style: tx(11, c: C.faint, h: 1.5)),
              ),
              const SizedBox(height: 18),
              const SectionHead('رموز المحلات المسجّلة', sub: 'لكل محل رمز خاص: يفتح طلبه باسمه وأسعاره'),
              const SizedBox(height: 10),
              Field(ctl: _q, label: 'بحث عن محل', icon: Icons.search_rounded, onChanged: (_) => setState(() {})),
              if (list.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('لا محلات', style: tx(13, c: C.faint)))),
              for (final s in list.take(80))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DCard(
                    radius: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    onTap: () => pushScreen(context, ShopQrScreen(shopId: s.id)),
                    child: Row(
                      children: <Widget>[
                        Avatar2(s.name, size: 38),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(14.5, w: FontWeight.w600)),
                              if (s.phone.isNotEmpty) Text(s.phone, textDirection: TextDirection.ltr, style: tx(11.5, c: C.dim)),
                            ],
                          ),
                        ),
                        if (s.pending) const Padding(padding: EdgeInsetsDirectional.only(end: 8), child: Tag('بانتظار الموافقة', color: C.pink)),
                        Icon(Icons.qr_code_2_rounded, color: s.qcode.isEmpty ? C.faint : C.lime, size: 26),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── رمز محل واحد ─────────────────────────
class ShopQrScreen extends StatefulWidget {
  const ShopQrScreen({super.key, required this.shopId});
  final String shopId;
  @override
  State<ShopQrScreen> createState() => _ShopQrScreenState();
}

class _ShopQrScreenState extends State<ShopQrScreen> {
  final GlobalKey _key = GlobalKey();
  String _code = '';
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(false));
  }

  Future<void> _load(bool rotate) async {
    final st = Ctx.read(context);
    final shop = st.shopById(widget.shopId);
    if (shop == null) return;
    if (!rotate && shop.qcode.isNotEmpty) {
      setState(() => _code = shop.qcode);
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final c = await st.shopCode(shop.id, rotate: rotate);
      if (mounted) setState(() => _code = c);
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate() async {
    final ok = await confirmBox(context, 'رمز جديد لهذا المحل؟', 'الرمز القديم (المطبوع أو المرسَل) يتوقف عن العمل فورًا.', ok: 'إنشاء رمز جديد', danger: true);
    if (ok) await _load(true);
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final shop = st.shopById(widget.shopId);
        if (shop == null) return ScreenFrame(st: st, title: 'رمز المحل', child: Center(child: Text('المحل غير موجود', style: tx(14, c: C.dim))));
        final code = _code.isNotEmpty ? _code : shop.qcode;
        final link = code.isEmpty ? '' : shopLink(st, code);
        final biz = st.settings['business'] is Map ? toS((st.settings['business'] as Map)['name']) : '';
        final bizPhone = st.settings['business'] is Map ? toS((st.settings['business'] as Map)['phone']) : '';
        return ScreenFrame(
          st: st,
          title: 'رمز ${shop.name}',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: <Widget>[
              if (_err != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: GlassBox(tint: C.warn, radius: 16, padding: const EdgeInsets.all(12), child: Text(_err!, style: tx(12.5, h: 1.5)))),
              if (code.isEmpty)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: C.lime)))
              else ...<Widget>[
                Center(child: QrPoster(boundaryKey: _key, business: biz, headline: 'اطلب بضاعتك بدون تنقّل', title: shop.name, data: link, foot: bizPhone.isEmpty ? '' : 'للاستفسار: $bizPhone')),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _QrBtn(
                        icon: Icons.image_rounded,
                        label: 'مشاركة الصورة',
                        onTap: () async {
                          try {
                            final png = await capturePng(_key);
                            if (png != null) await shareBytes(png, 'QR-order.png', text: 'رابط طلب ${shop.name}: $link');
                          } catch (e) {
                            if (context.mounted) toast(context, errText(e), bad: true);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _QrBtn(icon: Icons.chat_rounded, label: 'واتساب للمحل', onTap: () => openWhatsapp(shop.phone, 'مرحبًا، هذا رابطكم الخاص لطلب بضاعتكم مباشرة من عندنا بأسعاركم:\n$link'))),
                  ],
                ),
                const SizedBox(height: 8),
                _QrBtn(icon: Icons.open_in_new_rounded, label: 'فتح صفحة هذا المحل (تجربة)', onTap: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)),
                const SizedBox(height: 8),
                _QrBtn(icon: Icons.autorenew_rounded, label: 'رمز جديد (يُبطل القديم)', color: C.bad, onTap: _busy ? null : _rotate),
                const SizedBox(height: 14),
                Text(link, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: tx(11, c: C.faint, h: 1.5)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _QrBtn extends StatelessWidget {
  const _QrBtn({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.lime;
    return Pressable(
      scale: 0.97,
      onTap: onTap == null
          ? null
          : () {
              Hx.tap();
              onTap!();
            },
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withValues(alpha: 0.30))),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 19, color: c),
              const SizedBox(width: 7),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(13, c: c, w: FontWeight.w600))),
            ],
          ),
        ),
      ),
    );
  }
}
