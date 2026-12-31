import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'home.dart';
import 'pulse.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets.dart';

/// البوابة: شاشة البداية ← (إعداد ناقص) ← ربط الجهاز ← الموافقة ← قفل PIN ← التطبيق
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    final c = Ctx.of(context);
    final st = c.st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        if (!st.ready || !_splashDone) {
          return SplashPulse(
            count: st.ready ? st.salesToday.length : 0,
            onDone: () {
              if (mounted) setState(() => _splashDone = true);
            },
          );
        }
        if (!cloudConfigured) return const _SetupMissing();
        if (!st.linked) return const LoginScreen();
        if (!st.consented) return const ConsentScreen();
        if (st.locked) return const LockScreen();
        return const HomeShell();
      },
    );
  }
}

class _SetupMissing extends StatelessWidget {
  const _SetupMissing();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Icon(Icons.cloud_off_rounded, size: 64, color: C.warn),
              const SizedBox(height: 18),
              Text('لم يُربط التطبيق بقاعدة البيانات', style: tx(20, w: FontWeight.w700), textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text('شغّل في Termux:  bash setup-cloud.sh  ثم أعد بناء التطبيق.', style: tx(14, c: C.dim), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── ربط الجهاز ─────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _ctl = TextEditingController();
  bool _busy = false;
  String? _err;
  int _shakeN = 0;

  Future<void> _go() async {
    final code = _ctl.text.trim();
    if (code.length < 8) {
      setState(() {
        _err = 'أدخل الرمز كاملًا (10 خانات)';
        _shakeN++;
      });
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Ctx.of(context).st.claim(code);
      Hx.heartbeat();
    } catch (e) {
      Hx.warn();
      if (mounted) {
        setState(() {
          _err = errText(e);
          _shakeN++;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            PulseStrip(st: st, height: 70),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(gradient: C.brand, borderRadius: BorderRadius.circular(28), boxShadow: <BoxShadow>[BoxShadow(color: C.violet.withValues(alpha: 0.5), blurRadius: 30)]),
                      child: const Icon(Icons.key_rounded, color: Colors.white, size: 40),
                    ),
                    const SizedBox(height: 22),
                    Text('ربط هذا الجهاز', textAlign: TextAlign.center, style: tx(24, w: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('أدخل الرمز الذي أعطاك إياه المالك', textAlign: TextAlign.center, style: tx(14, c: C.dim)),
                    const SizedBox(height: 28),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: _ctl,
                        textAlign: TextAlign.center,
                        textCapitalization: TextCapitalization.characters,
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 11,
                        style: tx(26, w: FontWeight.w700, ls: 4),
                        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]'))],
                        decoration: const InputDecoration(counterText: '', hintText: 'XXXXX-XXXXX'),
                        onSubmitted: (_) => _go(),
                      ),
                    ),
                    if (_err != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Shaker(trigger: _shakeN, sound: false, child: Text(_err!, textAlign: TextAlign.center, style: tx(13.5, c: C.bad))),
                    ],
                    const SizedBox(height: 22),
                    BigButton(icon: Icons.link_rounded, label: 'ربط الجهاز', busy: _busy, onTap: _go),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── الموافقة ─────────────────────────
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});
  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _ok = false;

  Widget _item(IconData icon, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassBox(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: C.violet.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: C.violetL, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: tx(14.5, w: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(body, style: tx(12.5, c: C.dim, h: 1.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            PulseStrip(st: st, height: 54),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                children: <Widget>[
                  Text('قبل أن نبدأ', style: tx(24, w: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('هذا ما يفعله التطبيق على هاتفك بكل وضوح:', style: tx(13.5, c: C.dim)),
                  const SizedBox(height: 16),
                  _item(Icons.timer_outlined, 'التتبع أثناء الدوام فقط', 'لا يُسجَّل موقعك إلا بعد أن تضغط «بدء الدوام»، ويتوقف فور «إنهاء الدوام».'),
                  _item(Icons.visibility_outlined, 'من يرى بياناتك', 'صاحب العمل (المالك) فقط: مسارك ومبيعاتك وتحصيلاتك. لا أحد غيره.'),
                  _item(Icons.phone_android_rounded, 'ما لا يصل إليه التطبيق', 'رسائلك وصورك وجهات اتصالك وتطبيقاتك الأخرى — لا يقرؤها ولا يرسلها.'),
                  _item(Icons.notifications_active_outlined, 'إشعار دائم', 'أثناء الدوام يظهر إشعار ثابت يخبرك أن التتبع يعمل.'),
                  _item(Icons.lock_outline_rounded, 'قفل اختياري', 'يمكنك وضع رمز PIN من الإعدادات لحماية التطبيق وبيعاتك.'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                children: <Widget>[
                  Pressable(
                    onTap: () {
                      Hx.tap();
                      setState(() => _ok = !_ok);
                    },
                    child: Row(
                      children: <Widget>[
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: _ok ? C.violet : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _ok ? C.violet : C.faint, width: 2),
                          ),
                          child: _ok ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text('قرأت ما سبق وأوافق على تسجيل موقعي أثناء الدوام', style: tx(13.5))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  BigButton(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'أوافق وأبدأ',
                    onTap: _ok ? () => st.setPref('consent', DateTime.now().millisecondsSinceEpoch) : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── قفل PIN ─────────────────────────
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, required this.onComplete, this.error});
  final String title;
  final Future<bool> Function(String pin) onComplete; // true = مقبول
  final String? error;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  bool _wrong = false;

  Future<void> _add(String d) async {
    if (_pin.length >= 4) return;
    Hx.tap();
    setState(() {
      _pin += d;
      _wrong = false;
    });
    if (_pin.length == 4) {
      final ok = await widget.onComplete(_pin);
      if (!ok && mounted) {
        Hx.warn();
        setState(() {
          _pin = '';
          _wrong = true;
        });
      }
    }
  }

  void _del() {
    if (_pin.isEmpty) return;
    Hx.tap();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Widget _key(String label, {VoidCallback? onTap, IconData? icon}) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 74,
        height: 74,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: onTap == null ? Colors.transparent : C.surface2, shape: BoxShape.circle, border: onTap == null ? null : Border.all(color: C.line)),
        child: icon != null ? Icon(icon, color: C.dim) : Text(label, style: tx(26, w: FontWeight.w500)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(widget.title, style: tx(18, w: FontWeight.w600)),
        const SizedBox(height: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: List<Widget>.generate(4, (i) {
            final on = i < _pin.length;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 16,
              height: 16,
              decoration: BoxDecoration(shape: BoxShape.circle, color: on ? (_wrong ? C.bad : C.glow) : Colors.transparent, border: Border.all(color: _wrong ? C.bad : C.faint, width: 2)),
            );
          }),
        ),
        const SizedBox(height: 8),
        SizedBox(height: 20, child: _wrong ? Text(widget.error ?? 'رمز غير صحيح', style: tx(12.5, c: C.bad)) : null),
        const SizedBox(height: 10),
        for (final row in const <List<String>>[
          <String>['1', '2', '3'],
          <String>['4', '5', '6'],
          <String>['7', '8', '9'],
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: row.map((d) => Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _key(d, onTap: () => _add(d)))).toList(),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _key('', onTap: null)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _key('0', onTap: () => _add('0'))),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _key('', onTap: _del, icon: Icons.backspace_outlined)),
            ],
          ),
        ),
      ],
    );
  }
}

class LockScreen extends StatelessWidget {
  const LockScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: <Widget>[
              PulseStrip(st: st, height: 60),
              Expanded(
                child: Center(
                  child: PinPad(
                    title: 'أدخل رمز القفل',
                    onComplete: (pin) async {
                      if (st.checkPin(pin)) {
                        st.unlock();
                        return true;
                      }
                      return false;
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
