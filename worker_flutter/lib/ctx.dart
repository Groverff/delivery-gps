import 'package:flutter/widgets.dart';

import 'api.dart';
import 'state.dart';
import 'tracker.dart';

/// يمرّر حالة التطبيق والمتتبّع لكل الشاشات
class Ctx extends InheritedWidget {
  const Ctx({super.key, required this.st, required this.tracker, required super.child});
  final AppState st;
  final Tracker tracker;

  static Ctx of(BuildContext context) {
    final c = context.dependOnInheritedWidgetOfExactType<Ctx>();
    assert(c != null, 'Ctx missing');
    return c!;
  }

  @override
  bool updateShouldNotify(Ctx old) => false;
}

String errText(Object e) {
  if (e is OfflineError) return 'لا يوجد اتصال بالإنترنت';
  if (e is ApiError) {
    switch (e.message) {
      case 'invalid_code':
        return 'الرمز غير صحيح';
      case 'too_many_attempts':
        return 'محاولات كثيرة. انتظر 10 دقائق ثم أعد المحاولة';
      case 'not_a_worker':
      case 'session_lost':
        return 'انتهى ربط الجهاز. أدخل الرمز من جديد';
    }
    if (e.message.toLowerCase().contains('anonymous')) return 'فعّل «Anonymous sign-ins» في لوحة Supabase';
    return 'خطأ: ${e.message}';
  }
  return 'خطأ غير متوقع';
}
