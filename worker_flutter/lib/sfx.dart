import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import 'disk.dart';

/// أصوات التطبيق. مولَّدة من الكود (assets/sfx) فلا حقوق نشر عليها.
/// كل الأخطاء تُبتلع عمدًا: فشل الصوت لا يجوز أن يوقف أي شاشة.
class Sfx {
  static bool on = true;
  static double vol = 0.7;
  static final Map<String, AudioPlayer> _players = <String, AudioPlayer>{};
  static int _lastMs = 0;
  static final Disk _disk = Disk();

  /// يقرأ إعداد الصوت المحفوظ (مرة عند بدء التطبيق).
  static Future<void> load() async {
    try {
      await _disk.init();
      final j = await _disk.read('sfxprefs');
      if (j is Map) {
        on = j['on'] != false;
        final v = j['vol'];
        if (v is num) vol = v.toDouble().clamp(0.0, 1.0).toDouble();
      }
    } catch (_) {}
    unawaited(warm());
  }

  static Future<void> save() async {
    try {
      await _disk.write('sfxprefs', <String, dynamic>{'on': on, 'vol': vol});
    } catch (_) {}
  }

  /// يجهّز أهم الأصوات مسبقًا كي لا يتأخر أول نقر.
  static Future<void> warm() async {
    for (final n in const <String>['tap', 'pop', 'whoosh', 'back', 'success', 'error']) {
      try {
        final p = await _player(n);
        await p.setSource(AssetSource('sfx/$n.wav'));
      } catch (_) {}
    }
  }

  static Future<AudioPlayer> _player(String name) async {
    final old = _players[name];
    if (old != null) return old;
    final p = AudioPlayer();
    _players[name] = p;
    await p.setPlayerMode(PlayerMode.lowLatency);
    await p.setReleaseMode(ReleaseMode.stop);
    return p;
  }

  /// soft = صوت خفيف يُتجاهل إن سبقه صوت قبل أقل من 70 مللي ثانية (لا تتراكم النقرات).
  static void play(String name, {double gain = 1.0, bool soft = false}) {
    if (!on || vol <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (soft && now - _lastMs < 70) return;
    _lastMs = now;
    unawaited(_go(name, gain));
  }

  static Future<void> _go(String name, double gain) async {
    try {
      final p = await _player(name);
      final v = (vol * gain).clamp(0.0, 1.0).toDouble();
      await p.stop();
      await p.play(AssetSource('sfx/$name.wav'), volume: v);
    } catch (_) {}
  }

  static void later(Duration d, void Function() f) {
    Timer(d, f);
  }

  // ── أسماء مقروءة لكل حدث ──
  static void tap() => play('tap', gain: 0.9, soft: true);
  static void tick() => play('tick', gain: 0.8, soft: true);
  static void pop() => play('pop', gain: 0.8, soft: true);
  static void toggle(bool v) => play(v ? 'on' : 'off', gain: 0.9);
  static void page() => play('whoosh', gain: 0.55);
  static void back() => play('back', gain: 0.5);
  static void success() => play('success');
  static void cash() => play('cash');
  static void error() => play('error', gain: 0.9);
  static void sync() => play('sync', gain: 0.8);
  static void horn() => play('horn', gain: 0.85);

  /// محرك دراجة نارية (العامل) أو سيارة (المالك).
  static void moto() => play('moto');
  static void car() => play('car');
}
