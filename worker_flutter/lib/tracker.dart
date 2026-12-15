import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:geolocator_android/geolocator_android.dart';
import 'package:permission_handler/permission_handler.dart';

import 'state.dart';

/// المتتبّع: أثناء «الدوام» يعمل كخدمة أمامية (إشعار دائم) ويسجّل المسار للمالك.
/// خارج الدوام لا يسجّل شيئًا؛ يعمل فقط وقت فتح الخريطة لعرض موقعك لك.
class Tracker {
  final AppState st;
  Tracker(this.st);

  StreamSubscription<Position>? _sub;
  String _mode = 'off';
  bool _ui = false;
  String? problem; // permission_denied | service_off

  bool get running => _sub != null;

  Future<bool> _ensurePermission() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        problem = 'permission_denied';
        return false;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        problem = 'service_off';
        return false;
      }
      problem = null;
      return true;
    } catch (_) {
      problem = 'permission_denied';
      return false;
    }
  }

  /// الخريطة (أو شاشة تحتاج الموقع) مفتوحة
  Future<void> setUi(bool v) async {
    _ui = v;
    await apply();
  }

  /// يُستدعى بعد تغيير حالة الدوام أو الشاشة
  Future<void> apply() async {
    final want = st.shiftOn ? 'shift' : (_ui ? 'ui' : 'off');
    if (want == _mode && (want == 'off' || _sub != null)) return;
    await _sub?.cancel();
    _sub = null;
    _mode = 'off';
    if (want == 'off') return;
    if (!await _ensurePermission()) return;
    if (want == 'shift') {
      try {
        await Permission.notification.request();
      } catch (_) {}
    }
    final LocationSettings settings = want == 'shift'
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 6,
            intervalDuration: const Duration(seconds: 5),
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: 'مركز القيادة — دوامك نشط',
              notificationText: 'يُسجَّل مسارك أثناء الدوام فقط. أنهِ الدوام من التطبيق عند الانتهاء.',
              enableWakeLock: true,
            ),
          )
        : AndroidSettings(accuracy: LocationAccuracy.high, distanceFilter: 3, intervalDuration: const Duration(seconds: 2));
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_on, onError: (Object _) {});
    _mode = want;
  }

  void _on(Position p) {
    final speed = p.speed < 0 ? 0.0 : p.speed;
    final heading = p.heading < 0 ? 0.0 : p.heading;
    final f = Fix(DateTime.now().millisecondsSinceEpoch, p.latitude, p.longitude, speed, heading, p.accuracy);
    st.onFix(f, record: st.shiftOn && p.accuracy < 80);
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _mode = 'off';
  }
}
