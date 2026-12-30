import 'package:flutter/material.dart';

import 'ctx.dart';
import 'haptics.dart';
import 'kinds.dart';
import 'omodels.dart';
import 'photo.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';
import 'util.dart';
import 'widgets.dart';

/// «اليوم 14:05» أو «أمس 14:05» أو التاريخ إن كانت أقدم
String opWhen(int ts) {
  final k = dayKeyOf(ts);
  final today = todayKey();
  if (k == today) return clockOf(ts);
  if (k == addDays(today, -1)) return 'أمس ${clockOf(ts)}';
  final p = k.split('-');
  return '${p[2]}/${p[1]} ${clockOf(ts)}';
}

/// صفّ عملية (بيع أو تحصيل). الضغط عليه يفتح تفاصيلها وفيها زر الحذف.
class OpTile extends StatelessWidget {
  const OpTile({super.key, required this.op, required this.st, this.showWorker = true});
  final OOp op;
  final AppState st;
  final bool showWorker;

  @override
  Widget build(BuildContext context) {
    final w = st.workerById(op.workerId);
    final shop = st.shopById(op.shopId);
    final k = kindOf(shop?.kind ?? 'shop');
    final rest = op.isSale ? op.sale!.total - op.sale!.paid : 0.0;
    final who = showWorker ? '${w?.name ?? 'عامل'} • ' : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        scale: 0.98,
        onTap: () {
          Hx.light();
          showOpSheet(context, st, op);
        },
        child: GlassBox(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              PhotoThumb(path: shop?.photo ?? '', icon: op.isSale ? k.icon : Icons.payments_rounded, color: op.isSale ? k.color : C.ok, size: 40, radius: 13),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(shop == null ? 'محل محذوف' : st.placeName(shop), maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(13.5, w: FontWeight.w600)),
                    Text('$who${op.isSale ? '' : 'تحصيل • '}${opWhen(op.ts)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: tx(11.5, c: C.dim)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(op.isSale ? money(op.amount) : '+${money(op.amount)}', style: tx(15, w: FontWeight.w700, c: op.isSale ? C.text : C.ok)),
                  if (rest > 0.5) Text('متبقّي ${money(rest)}', style: tx(10.5, c: C.warn)),
                  if (op.isSale && op.sale!.ackKind == 'ok') Row(mainAxisSize: MainAxisSize.min, children: <Widget>[const Icon(Icons.verified_rounded, size: 12, color: C.ok), const SizedBox(width: 3), Text('أكّد الاستلام', style: tx(10.5, c: C.ok))]),
                  if (op.isSale && op.sale!.hasOpenIssue) Row(mainAxisSize: MainAxisSize.min, children: <Widget>[const Icon(Icons.report_problem_rounded, size: 12, color: C.warn), const SizedBox(width: 3), Text('ملاحظة من المحل', style: tx(10.5, c: C.warn))]),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_left_rounded, color: C.faint, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// تفاصيل العملية + حذفها
Future<void> showOpSheet(BuildContext context, AppState st, OOp op) {
  return showSheet<void>(context, (ctx) => _OpSheet(op: op, st: st, host: context));
}

class _OpSheet extends StatefulWidget {
  const _OpSheet({required this.op, required this.st, required this.host});
  final OOp op;
  final AppState st;
  final BuildContext host;

  @override
  State<_OpSheet> createState() => _OpSheetState();
}

class _OpSheetState extends State<_OpSheet> {
  bool _busy = false;

  void _snack(ScaffoldMessengerState m, String msg, {bool bad = false, SnackBarAction? action}) {
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: bad ? const Color(0xFF7F1D1D) : C.surface3,
          duration: Duration(seconds: action == null ? 3 : 8),
          content: Text(msg, style: tx(13.5)),
          action: action,
        ),
      );
  }

  Future<void> _delete() async {
    final op = widget.op;
    final st = widget.st;
    // نحفظ مدير الرسائل الآن: بعد الحذف يختفي الصفّ من القائمة ويصير سياقه غير صالح
    final messenger = ScaffoldMessenger.of(widget.host);
    final what = op.isSale ? 'وصل التسليم' : 'سند القبض';
    final no = op.receiptNo.isEmpty ? '' : ' ${op.receiptNo}';
    final body = op.isSale
        ? 'سيُحذف $what$no (${money(op.amount)} ${st.currency}).\nترجع الكميات إلى سيارة العامل، ويُعاد حساب دين العميل، وتختفي العملية من تطبيق العامل عند مزامنته.'
        : 'سيُحذف $what$no (${money(op.amount)} ${st.currency}).\nيُعاد حساب دين العميل، وتختفي العملية من تطبيق العامل عند مزامنته.';
    final ok = await confirmBox(context, 'حذف هذه العملية؟', body, ok: 'نعم، احذفها', danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await st.deleteOp(op);
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      _snack(messenger, errText(e), bad: true);
      return;
    }
    Hx.tap();
    if (mounted) Navigator.of(context).pop();
    _snack(
      messenger,
      'تم حذف العملية',
      action: SnackBarAction(
        label: 'تراجع',
        textColor: C.glow,
        onPressed: () async {
          try {
            await st.restoreOp(op);
            _snack(messenger, 'أُعيدت العملية');
          } catch (e) {
            _snack(messenger, errText(e), bad: true);
          }
        },
      ),
    );
  }

  Widget _kv(String k, String v, {Color? c, bool ltr = false}) {
    final t = Text(v, textAlign: TextAlign.end, style: tx(13.5, w: FontWeight.w600, c: c ?? C.text));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Text(k, style: tx(12.5, c: C.dim)),
          const SizedBox(width: 12),
          Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: ltr ? Directionality(textDirection: TextDirection.ltr, child: t) : t)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.op;
    final st = widget.st;
    final w = st.workerById(op.workerId);
    final shop = st.shopById(op.shopId);
    final sale = op.sale;
    final cur = st.currency;
    final rest = sale == null ? 0.0 : sale.total - sale.paid;
    final maxH = MediaQuery.of(context).size.height * 0.72;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(op.isSale ? Icons.receipt_long_rounded : Icons.payments_rounded, color: op.isSale ? C.violetL : C.ok, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(op.isSale ? 'وصل تسليم' : 'سند قبض', style: tx(19, w: FontWeight.w700))),
              if (op.receiptNo.isNotEmpty) Directionality(textDirection: TextDirection.ltr, child: Tag(op.receiptNo, color: C.violetL)),
            ],
          ),
          const SizedBox(height: 10),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  GlassBox(
                    radius: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Column(
                      children: <Widget>[
                        _kv('العميل', shop == null ? 'محل محذوف' : st.placeName(shop)),
                        _kv('العامل', w?.name ?? 'عامل'),
                        _kv('الوقت', opWhen(op.ts)),
                      ],
                    ),
                  ),
                  if (sale != null && sale.lines.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    GlassBox(
                      radius: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Column(
                        children: <Widget>[
                          for (final l in sale.lines)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: <Widget>[
                                  Expanded(child: Text(toS(l['name']).isEmpty ? 'منتج' : toS(l['name']), maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13.5))),
                                  const SizedBox(width: 8),
                                  Text('${qtyStr(toD(l['qty']))} × ${money(toD(l['price']))}', style: tx(11.5, c: C.dim)),
                                  const SizedBox(width: 10),
                                  Text(money(toD(l['qty']) * toD(l['price'])), style: tx(13.5, w: FontWeight.w700)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  GlassBox(
                    radius: 18,
                    tint: op.isSale ? C.violet : C.ok,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Column(
                      children: <Widget>[
                        if (sale != null) ...<Widget>[
                          _kv('الإجمالي', '${money(sale.total)} $cur'),
                          _kv('المدفوع', '${money(sale.paid)} $cur', c: C.ok),
                          if (rest > 0.5) _kv('المتبقي (دين)', '${money(rest)} $cur', c: C.warn),
                        ] else
                          _kv('المبلغ المحصَّل', '${money(op.amount)} $cur', c: C.ok),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          BigButton(icon: Icons.delete_rounded, label: 'حذف هذه العملية', danger: true, busy: _busy, onTap: _delete),
          const SizedBox(height: 4),
          Text('عند الحذف تختفي من تطبيق العامل أيضًا.', textAlign: TextAlign.center, style: tx(11.5, c: C.faint)),
        ],
      ),
    );
  }
}

// ───────────────────────── عمليات حذفها العامل ─────────────────────────
String wdelTitle(AppState st, OOp op) {
  final w = st.workerById(op.workerId);
  return 'حذف ${w?.name ?? 'العامل'} ${op.isSale ? 'وصل تسليم' : 'سند قبض'}';
}

String wdelSub(AppState st, OOp op) {
  final shop = st.shopById(op.shopId);
  return '${shop == null ? '' : '${st.placeName(shop)} • '}${money(op.amount)} ${st.currency} • اضغط للتفاصيل';
}

/// تفاصيل عملية حذفها العامل، مع خيار الاسترجاع أو الاكتفاء بالاطّلاع
Future<void> showWorkerDeletedSheet(BuildContext context, AppState st, OOp op) {
  return showSheet<void>(context, (ctx) => _WDelSheet(op: op, st: st, host: context));
}

class _WDelSheet extends StatefulWidget {
  const _WDelSheet({required this.op, required this.st, required this.host});
  final OOp op;
  final AppState st;
  final BuildContext host;

  @override
  State<_WDelSheet> createState() => _WDelSheetState();
}

class _WDelSheetState extends State<_WDelSheet> {
  bool _busy = false;

  Future<void> _restore() async {
    final messenger = ScaffoldMessenger.of(widget.host);
    setState(() => _busy = true);
    try {
      await widget.st.restoreWorkerDeleted(widget.op);
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: const Color(0xFF7F1D1D), content: Text(errText(e), style: tx(13.5))));
      return;
    }
    Hx.tap();
    if (mounted) Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, backgroundColor: C.surface3, content: Text('أُعيدت العملية، وتعود للعامل عند مزامنته', style: tx(13.5))));
  }

  Future<void> _ack() async {
    await widget.st.ackWorkerDeleted(widget.op);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _kv(String k, String v, {Color? c}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Text(k, style: tx(12.5, c: C.dim)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.end, style: tx(13.5, w: FontWeight.w600, c: c ?? C.text))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final op = widget.op;
    final st = widget.st;
    final w = st.workerById(op.workerId);
    final shop = st.shopById(op.shopId);
    final cur = st.currency;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(Icons.delete_sweep_rounded, color: C.bad, size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(wdelTitle(st, op), style: tx(18, w: FontWeight.w700))),
          ],
        ),
        const SizedBox(height: 10),
        GlassBox(
          radius: 18,
          tint: C.bad,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: <Widget>[
              _kv('العميل', shop == null ? 'محل محذوف' : st.placeName(shop)),
              _kv('العامل', w?.name ?? 'عامل'),
              _kv('وقت العملية', opWhen(op.ts)),
              if (op.receiptNo.isNotEmpty) _kv('رقم الوصل', op.receiptNo),
              _kv(op.isSale ? 'الإجمالي' : 'المبلغ المحصَّل', '${money(op.amount)} $cur', c: C.warn),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          op.isSale ? 'الكميات رجعت إلى سيارة العامل ودين العميل أُعيد حسابه. إن كان الحذف خاطئًا اضغط «استرجاع».' : 'دين العميل أُعيد حسابه. إن كان الحذف خاطئًا اضغط «استرجاع».',
          textAlign: TextAlign.center,
          style: tx(12, c: C.dim, h: 1.5),
        ),
        const SizedBox(height: 14),
        BigButton(icon: Icons.restore_rounded, label: 'استرجاع العملية', busy: _busy, onTap: _restore),
        const SizedBox(height: 6),
        TextButton(onPressed: _busy ? null : _ack, child: Text('حسنًا، اطّلعت', style: tx(14, c: C.dim))),
      ],
    );
  }
}
