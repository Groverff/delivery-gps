import 'package:flutter/services.dart';

/// اهتزازات مميّزة لكل حدث (تعمل بما يوفّره النظام دون مكتبات إضافية).
class Hx {
  /// نقرة خفيفة: تبديل، عدّاد
  static void tap() => HapticFeedback.selectionClick();

  /// ضغطة: فتح، اختيار
  static void light() => HapticFeedback.lightImpact();

  /// «نبضة قلب» مزدوجة عند إتمام تسليم
  static Future<void> heartbeat() async {
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 130));
    HapticFeedback.heavyImpact();
  }

  /// تنبيه / خطأ
  static Future<void> warn() async {
    HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 90));
    HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 90));
    HapticFeedback.heavyImpact();
  }
}
