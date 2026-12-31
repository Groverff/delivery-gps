import 'package:flutter/services.dart';

import 'sfx.dart';

/// اهتزازات مميّزة لكل حدث، ومعها صوت مناسب (يعمل بما يوفّره النظام + أصوات التطبيق).
class Hx {
  /// نقرة خفيفة: تبديل، عدّاد
  static void tap() {
    HapticFeedback.selectionClick();
    Sfx.tick();
  }

  /// ضغطة: فتح، اختيار
  static void light() {
    HapticFeedback.lightImpact();
    Sfx.pop();
  }

  /// «نبضة قلب» مزدوجة عند إتمام تسليم. quiet = بلا صوت (إن كان للحدث صوته الخاص).
  static Future<void> heartbeat({bool quiet = false}) async {
    if (!quiet) Sfx.success();
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 130));
    HapticFeedback.heavyImpact();
  }

  /// تنبيه / خطأ
  static Future<void> warn() async {
    Sfx.error();
    HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 90));
    HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 90));
    HapticFeedback.heavyImpact();
  }
}
