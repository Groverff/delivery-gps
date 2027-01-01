import 'package:flutter/material.dart';

import 'aurora.dart';
import 'config.dart';
import 'ctx.dart';
import 'fx.dart';
import 'haptics.dart';
import 'home.dart';
import 'pulse.dart';
import 'theme.dart';
import 'widgets.dart';

/// البوابة: شاشة البداية ← (إعداد ناقص) ← الدخول ← التطبيق
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        if (!st.ready || !_splashDone) {
          return SplashPulse(
            title: 'مركز القيادة',
            count: st.ready ? st.salesToday.length : 0,
            onDone: () {
              if (mounted) setState(() => _splashDone = true);
            },
          );
        }
        if (!cloudConfigured) return const _SetupMissing();
        if (!st.signedIn) return const LoginScreen();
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
      body: Stack(
        children: <Widget>[
          const AuroraBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: GlassPanel(
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const GlowTile(icon: Icons.cloud_off_rounded, color: C.warn, size: 64),
                      const SizedBox(height: 18),
                      Text('لم يُربط التطبيق بقاعدة البيانات', style: tx(20, w: FontWeight.w700), textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      Text('شغّل في Termux:  bash setup-cloud.sh  ثم أعد بناء التطبيق.', style: tx(14, c: C.dim), textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _mail = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  bool _busy = false;
  bool _create = false;
  bool _show = false;
  String? _err;
  int _shakeN = 0;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      _mail.text = Ctx.of(context).st.email;
    }
  }

  @override
  void dispose() {
    _mail.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final mail = _mail.text.trim();
    final pass = _pass.text;
    if (!mail.contains('@') || pass.length < 6) {
      setState(() {
        _err = 'أدخل بريدًا صحيحًا وكلمة سر من 6 أحرف على الأقل';
        _shakeN++;
      });
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await Ctx.of(context).st.signIn(mail, pass, create: _create);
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
  Widget build(BuildContext context) {
    final st = Ctx.of(context).st;
    return Scaffold(
      body: Stack(
        children: <Widget>[
          const AuroraBackground(intensity: 1.25),
          SafeArea(
            child: Column(
              children: <Widget>[
                PulseStrip(st: st, height: 70),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(26, 12, 26, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // الشعار ثلاثي الأبعاد مع هالة مدارية
                        Center(
                          child: SheenBox(
                            radius: 30,
                            period: const Duration(seconds: 5),
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: <BoxShadow>[BoxShadow(color: C.lime.withValues(alpha: 0.35), blurRadius: 40, spreadRadius: -8)],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Image.asset(
                                'assets/logo/hq_emblem.png',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  decoration: BoxDecoration(gradient: C.brand, borderRadius: BorderRadius.circular(30)),
                                  child: const Icon(Icons.hub_rounded, color: C.onBrand, size: 48),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        GradientText('مركز القيادة', textAlign: TextAlign.center, style: tx(28, w: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(
                          _create ? 'أنشئ حساب المالك (أول حساب يصبح المالك)' : 'سجّل دخولك بحساب المالك',
                          textAlign: TextAlign.center,
                          style: tx(13.5, c: C.dim),
                        ),
                        const SizedBox(height: 22),
                        GlassPanel(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: TextField(
                                  controller: _mail,
                                  keyboardType: TextInputType.emailAddress,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: tx(16),
                                  decoration: InputDecoration(labelText: 'البريد الإلكتروني', labelStyle: tx(13.5, c: C.dim), prefixIcon: const Icon(Icons.alternate_email_rounded, color: C.violetL)),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: TextField(
                                  controller: _pass,
                                  obscureText: !_show,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: tx(16),
                                  onSubmitted: (_) => _go(),
                                  decoration: InputDecoration(
                                    labelText: 'كلمة السر',
                                    labelStyle: tx(13.5, c: C.dim),
                                    prefixIcon: const Icon(Icons.lock_rounded, color: C.violetL),
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(() => _show = !_show),
                                      icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: C.dim),
                                    ),
                                  ),
                                ),
                              ),
                              if (_err != null) ...<Widget>[
                                const SizedBox(height: 12),
                                Shaker(trigger: _shakeN, sound: false, child: Text(_err!, textAlign: TextAlign.center, style: tx(13.5, c: C.bad, h: 1.5))),
                              ],
                              const SizedBox(height: 20),
                              BigButton(icon: _create ? Icons.person_add_rounded : Icons.login_rounded, label: _create ? 'إنشاء الحساب' : 'دخول', busy: _busy, onTap: _go),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () {
                                  Hx.tap();
                                  setState(() {
                                    _create = !_create;
                                    _err = null;
                                  });
                                },
                          child: Text(_create ? 'لدي حساب بالفعل — دخول' : 'أول مرة؟ إنشاء حساب المالك', style: tx(14, c: C.violetL)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
