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
      case 'delete_disabled':
        return 'المالك لا يسمح للعمال بحذف العمليات';
      case 'too_old':
        return 'لا يمكن حذف عملية مرّ عليها أكثر من 24 ساعة. اطلب من المالك';
      case 'op_not_found':
        return 'لم أجد هذه العملية';
      case 'not_allowed':
        return 'هذا المنتج غير مخصّص لك';
      case 'bad_qty':
      case 'bad_items':
        return 'الكمية غير صالحة';
      case 'no_such_product':
        return 'المنتج لم يعد موجودًا';
    }
    final low = e.message.toLowerCase();
    if (low.contains('could not find the function') || low.contains('schema cache')) return 'الميزة غير مفعّلة بعد في الخادم. أخبر المالك';
    if (e.message.toLowerCase().contains('anonymous')) return 'فعّل «Anonymous sign-ins» في لوحة Supabase';
    return 'خطأ: ${e.message}';
  }
  return 'خطأ غير متوقع';
}
