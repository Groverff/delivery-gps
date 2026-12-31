import 'package:flutter/material.dart';

import 'ctx.dart';
import 'fx.dart';
import 'gate.dart';
import 'haptics.dart';
import 'receipt_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets.dart';

Future<bool> _confirm(BuildContext context, String title, String body, {String ok = 'تأكيد', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.surface2,
      title: Text(title, style: tx(17, w: FontWeight.w600)),
      content: Text(body, style: tx(13.5, c: C.dim, h: 1.5)),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('رجوع', style: tx(14, c: C.dim))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok, style: tx(14, c: danger ? C.bad : C.glow, w: FontWeight.w600))),
      ],
    ),
  );
  return r == true;
}

/// إدخال رمز قفل جديد مرّتين. يعيد الرمز أو null.
Future<String?> _newPin(BuildContext context) {
  return showSheet<String>(context, (ctx) => const _NewPinFlow());
}

class _NewPinFlow extends StatefulWidget {
  const _NewPinFlow();
  @override
  State<_NewPinFlow> createState() => _NewPinFlowState();
}

class _NewPinFlowState extends State<_NewPinFlow> {
  String? _first;

  @override
  Widget build(BuildContext context) {
    return PinPad(
      key: ValueKey<bool>(_first == null),
      title: _first == null ? 'اختر رمزًا من 4 أرقام' : 'أعد إدخال الرمز للتأكيد',
      error: 'الرمزان غير متطابقين',
      onComplete: (pin) async {
        if (_first == null) {
          setState(() => _first = pin);
          return true;
        }
        if (pin == _first) {
          Navigator.pop(context, pin);
          return true;
        }
        setState(() => _first = null);
        return false;
      },
    );
  }
}

/// التحقق من الرمز الحالي. يعيد true عند النجاح.
Future<bool> _verifyPin(BuildContext context, AppState st) async {
  final ok = await showSheet<bool>(
    context,
    (ctx) => PinPad(
      title: 'أدخل الرمز الحالي',
      onComplete: (pin) async {
        if (st.checkPin(pin)) {
          Navigator.pop(ctx, true);
          return true;
        }
        return false;
      },
    ),
  );
  return ok == true;
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    return ScreenFrame(
      st: st,
      title: 'الإعدادات',
      child: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final printer = st.pref<String>('printerName', '');
          final mac = st.pref<String>('printerMac', '');
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: <Widget>[
              const SoundSettingsCard(),
              // الحساب
              GlassBox(
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(gradient: C.brand, shape: BoxShape.circle),
                      child: const Icon(Icons.person_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(st.workerName, style: tx(17, w: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(toS(st.business['name']).isEmpty ? 'مرتبط بحساب المالك' : toS(st.business['name']), style: tx(12.5, c: C.dim)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // المزامنة
              _section('المزامنة'),
              GlassBox(
                child: Column(
                  children: <Widget>[
                    _line(Icons.cloud_done_rounded, 'آخر مزامنة', st.lastSync == null ? '—' : '${hhmm(st.lastSync!)}  ${dmy(st.lastSync!)}'),
                    _line(Icons.upload_rounded, 'عمليات بانتظار الرفع', '${st.pendingCount}', color: st.pendingCount > 0 ? C.warn : C.ok),
                    if (st.lastError != null) _line(Icons.error_outline_rounded, 'آخر خطأ', st.lastError!, color: C.bad),
                    const SizedBox(height: 8),
                    BigButton(
                      icon: Icons.sync_rounded,
                      label: 'مزامنة الآن',
                      height: 48,
                      busy: st.syncing,
                      onTap: () async {
                        await st.sync();
                        if (context.mounted) toast(context, st.lastError == null ? 'تمت المزامنة' : 'تعذّرت المزامنة', bad: st.lastError != null);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // الطباعة
              _section('الطباعة'),
              GlassBox(
                child: Column(
                  children: <Widget>[
                    _tap(
                      Icons.print_rounded,
                      'الطابعة',
                      mac.isEmpty ? 'لم تُحدَّد' : (printer.isEmpty ? mac : printer),
                      () async {
                        await pickPrinter(context, st);
                      },
                    ),
                    const Divider(height: 18),
                    Row(
                      children: <Widget>[
                        const Icon(Icons.receipt_long_rounded, color: C.violetL, size: 22),
                        const SizedBox(width: 12),
                        Expanded(child: Text('عرض الورق', style: tx(14))),
                        _paperChip(st, 58),
                        const SizedBox(width: 8),
                        _paperChip(st, 80),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('اقرن الطابعة أولًا من إعدادات بلوتوث الهاتف، ثم اخترها هنا.', style: tx(11.5, c: C.faint, h: 1.5)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // الأمان
              _section('الأمان'),
              GlassBox(
                child: Column(
                  children: <Widget>[
                    if (!st.pinSet)
                      _tap(Icons.lock_outline_rounded, 'رمز قفل التطبيق', 'غير مفعّل — فعّله لحماية بيانات الزبائن', () async {
                        final p = await _newPin(context);
                        if (p != null) {
                          await st.setPin(p);
                          Hx.heartbeat();
                        }
                      })
                    else ...<Widget>[
                      _tap(Icons.lock_rounded, 'تغيير الرمز', 'مفعّل', () async {
                        if (!await _verifyPin(context, st)) return;
                        if (!context.mounted) return;
                        final p = await _newPin(context);
                        if (p != null) {
                          await st.setPin(p);
                          Hx.heartbeat();
                        }
                      }),
                      const Divider(height: 18),
                      _tap(Icons.lock_open_rounded, 'إلغاء الرمز', '', () async {
                        if (!await _verifyPin(context, st)) return;
                        await st.setPin('');
                        Hx.tap();
                      }),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // الخصوصية
              _section('الخصوصية'),
              GlassBox(
                child: Text(
                  'يُسجَّل موقعك ومسارك فقط أثناء «الدوام» الذي تبدؤه أنت، ويراه المالك وحده. '
                  'عند إنهاء الدوام يتوقف التسجيل تمامًا. يظهر إشعار دائم في الهاتف طوال الدوام.',
                  style: tx(12.5, c: C.dim, h: 1.7),
                ),
              ),
              const SizedBox(height: 22),

              // فك الربط
              BigButton(
                icon: Icons.link_off_rounded,
                label: 'فك ربط هذا الجهاز',
                danger: true,
                height: 50,
                onTap: () async {
                  final pend = st.pendingCount;
                  final ok = await _confirm(
                    context,
                    'فك الربط؟',
                    pend > 0
                        ? 'لديك $pend عملية لم تُرفع بعد وستضيع. حاول المزامنة أولًا.\n\nسيُطلب منك رمز الربط من جديد.'
                        : 'سيُطلب منك رمز الربط من جديد.',
                    ok: 'فك الربط',
                    danger: true,
                  );
                  if (!ok) return;
                  await st.unlink();
                  await c.tracker.apply();
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
              const SizedBox(height: 14),
              Center(child: Text('نبض التوزيع — نسخة العامل', style: tx(11, c: C.faint))),
            ],
          );
        },
      ),
    );
  }

  Widget _section(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text(t, style: tx(12.5, c: C.dim, w: FontWeight.w600)));

  Widget _line(IconData icon, String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: color ?? C.violetL),
          const SizedBox(width: 12),
          Text(label, style: tx(13.5)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: tx(13, c: color ?? C.dim, w: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _tap(IconData icon, String label, String value, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Row(
        children: <Widget>[
          Icon(icon, size: 22, color: C.violetL),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: tx(14)),
                if (value.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(value, style: tx(11.5, c: C.dim))),
              ],
            ),
          ),
          const Icon(Icons.chevron_left_rounded, color: C.faint),
        ],
      ),
    );
  }

  Widget _paperChip(AppState st, int mm) {
    final on = st.paperMm == mm;
    return Pressable(
      onTap: () {
        Hx.tap();
        st.setPref('paper', mm);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? C.violet.withValues(alpha: 0.28) : C.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? C.glow : C.line),
        ),
        child: Text('$mm مم', style: tx(12.5, c: on ? C.glow : C.dim, w: FontWeight.w600)),
      ),
    );
  }
}
