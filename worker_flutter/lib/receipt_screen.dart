import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'io.dart';
import 'models.dart';
import 'receipt.dart';
import 'receipt_render.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

/// شاشة الوصل: الورقة كما ستُطبع، وتحتها أزرار: واتساب لصاحب المحل، طباعة، مشاركة (نسختي).
/// النسخة الخاصة بالعامل تبقى دائمًا في «السجل» ويمكن فتحها وإعادة إرسالها/طباعتها في أي وقت.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key, this.sale, this.pay, this.fresh = false});
  final SaleRec? sale;
  final PayRec? pay;
  final bool fresh;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _in;
  ReceiptData? _data;
  Uint8List? _png;
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))..forward();
    if (widget.fresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showSuccessBurst(context, label: 'تمت التوصيلة', sound: false);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null) _build();
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  Future<void> _build() async {
    final st = Ctx.of(context).st;
    try {
      final d = widget.sale != null ? receiptForSale(st, widget.sale!) : receiptForPayment(st, widget.pay!);
      _data = d;
      final png = await receiptPng(d, width: st.paperMm >= 80 ? 576 : 384, scale: 2);
      if (!mounted) return;
      setState(() => _png = png);
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = 'تعذّر رسم الوصل');
    }
  }

  String get _fileName {
    final d = _data;
    final no = d == null ? 'receipt' : d.no.replaceAll(RegExp(r'[^A-Za-z0-9\-]'), '');
    return 'receipt-$no.png';
  }

  Future<void> _whatsapp() async {
    final d = _data;
    if (d == null) return;
    Hx.light();
    final ok = await Io.whatsappText(d.shopPhone, receiptText(d));
    if (!ok && mounted) {
      toast(context, 'تعذّر فتح واتساب. جرّب زر المشاركة', bad: true);
    }
  }

  Future<void> _shareImage() async {
    final d = _data;
    final p = _png;
    if (d == null || p == null) return;
    Hx.light();
    try {
      await Io.shareImage(p, _fileName, text: d.isPayment ? 'سند قبض ${d.no}' : 'وصل تسليم ${d.no}');
    } catch (_) {
      if (mounted) toast(context, 'تعذّرت المشاركة', bad: true);
    }
  }

  Future<void> _copyText() async {
    final d = _data;
    if (d == null) return;
    await Clipboard.setData(ClipboardData(text: receiptText(d)));
    Hx.tap();
    if (mounted) toast(context, 'نُسخ نص الوصل');
  }

  Future<void> _print() async {
    final c = Ctx.of(context);
    final st = c.st;
    final d = _data;
    if (d == null) return;
    var mac = st.pref<String>('printerMac', '');
    if (mac.isEmpty) {
      mac = await pickPrinter(context, st) ?? '';
      if (mac.isEmpty) return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final r = await Io.printReceipt(d, mac, st.paperMm);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == null) {
      Hx.heartbeat();
      toast(context, 'تمت الطباعة');
    } else {
      Hx.warn();
      final msg = switch (r) {
        'bt_permission' => 'اسمح للتطبيق باستعمال البلوتوث',
        'connect_failed' => 'تعذّر الاتصال بالطابعة. تأكد أنها تعمل ومقترنة',
        'write_failed' => 'انقطع الاتصال أثناء الطباعة',
        _ => 'تعذّرت الطباعة',
      };
      toast(context, msg, bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    final d = _data;
    final title = widget.pay != null ? 'سند قبض' : 'وصل تسليم';
    return ScreenFrame(
      st: st,
      title: d == null ? title : '$title ${d.no}',
      actions: <Widget>[
        if (widget.fresh)
          TextButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: Text('تم', style: tx(14, c: C.glow, w: FontWeight.w600)),
          ),
      ],
      back: !widget.fresh,
      child: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              children: <Widget>[
                if (widget.fresh)
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _in, curve: Curves.easeOut),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const Icon(Icons.favorite_rounded, color: C.ok, size: 18),
                          const SizedBox(width: 6),
                          Text('سُجّلت العملية وحُفظت نسختك', style: tx(13, c: C.ok, w: FontWeight.w500)),
                        ],
                      ),
                    ),
                  ),
                SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(CurvedAnimation(parent: _in, curve: Curves.easeOutCubic)),
                  child: FadeTransition(
                    opacity: CurvedAnimation(parent: _in, curve: Curves.easeOut),
                    child: _paper(),
                  ),
                ),
                if (_data != null && widget.sale != null && widget.sale!.pending)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Center(child: Tag('بانتظار الرفع للمالك عند توفر الإنترنت', color: C.warn, icon: Icons.cloud_off_rounded)),
                  ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
            decoration: const BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.line)), borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                IconAction(icon: Icons.chat_rounded, label: 'واتساب', primary: true, onTap: d == null ? null : _whatsapp),
                IconAction(icon: Icons.print_rounded, label: _busy ? '…' : 'طباعة', onTap: d == null || _busy ? null : _print, onLongPress: () => pickPrinter(context, st)),
                IconAction(icon: Icons.ios_share_rounded, label: 'نسختي', onTap: _png == null ? null : _shareImage),
                IconAction(icon: Icons.copy_rounded, label: 'نسخ النص', onTap: d == null ? null : _copyText),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paper() {
    if (_err != null) {
      return GlassBox(child: Center(child: Text(_err!, style: tx(14, c: C.bad))));
    }
    if (_png == null) {
      return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator(color: C.glow)));
    }
    return Center(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.memory(_png!, fit: BoxFit.fitWidth, filterQuality: FilterQuality.medium),
        ),
      ),
    );
  }
}

/// اختيار الطابعة من الأجهزة المقترنة. يعيد عنوان MAC أو null.
Future<String?> pickPrinter(BuildContext context, AppState st) async {
  final list = await Io.pairedPrinters();
  if (!context.mounted) return null;
  if (list.isEmpty) {
    toast(context, 'لا توجد طابعة مقترنة. اقرن الطابعة من إعدادات بلوتوث الهاتف أولًا', bad: true);
    return null;
  }
  final picked = await showSheet<String>(
    context,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('اختر الطابعة', style: tx(17, w: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('الأجهزة المقترنة بهاتفك', style: tx(12, c: C.dim)),
        const SizedBox(height: 10),
        for (final p in list)
          Pressable(
            onTap: () => Navigator.pop(ctx, p.macAdress),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.print_rounded, color: C.glow),
                  const SizedBox(width: 12),
                  Expanded(child: Text(p.name.isEmpty ? p.macAdress : p.name, style: tx(14.5, w: FontWeight.w500))),
                  Text(p.macAdress, style: tx(10.5, c: C.faint)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
  if (picked == null) return null;
  final match = list.where((p) => p.macAdress == picked).toList();
  await st.setPref('printerMac', picked);
  await st.setPref('printerName', match.isEmpty ? '' : match.first.name);
  return picked;
}
