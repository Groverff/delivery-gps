import 'package:flutter/widgets.dart';

import 'api.dart';
import 'state.dart';

/// يمرّر حالة التطبيق لكل الشاشات
class Ctx extends InheritedWidget {
  const Ctx({super.key, required this.st, required super.child});
  final AppState st;

  static Ctx of(BuildContext context) {
    final c = context.dependOnInheritedWidgetOfExactType<Ctx>();
    assert(c != null, 'Ctx missing');
    return c!;
  }

  /// قراءة بلا اشتراك (يصلح داخل initState)
  static AppState read(BuildContext context) {
    final c = context.getInheritedWidgetOfExactType<Ctx>();
    assert(c != null, 'Ctx missing');
    return c!.st;
  }

  @override
  bool updateShouldNotify(Ctx old) => false;
}

String errText(Object e) {
  if (e is OfflineError) return 'لا يوجد اتصال بالإنترنت';
  if (e is ApiError) {
    final m = e.message;
    final l = m.toLowerCase();
    if (l.contains('invalid login')) return 'البريد أو كلمة السر غير صحيحة';
    if (l.contains('already registered') || l.contains('already been registered')) return 'هذا البريد مسجّل. اضغط «دخول» بدل «حساب جديد»';
    if (m == 'confirm_email') return 'الحساب أُنشئ لكنه يحتاج تأكيد البريد. افتح رسالة التأكيد في بريدك ثم اضغط «دخول»';
    if (m == 'owner_exists') return 'هذا المشروع له مالك آخر بالفعل. سجّل الدخول بحساب المالك';
    if (m == 'owner_needs_email_account') return 'سجّل الدخول بالبريد وكلمة السر';
    if (m == 'session_lost' || e.status == 401) return 'انتهت الجلسة. سجّل الدخول من جديد';
    if (m == 'no_stock') return 'الكمية أكبر من مخزون المستودع';
    if (m == 'no_van_stock') return 'الكمية أكبر مما في السيارة';
    if (m == 'bad_qty') return 'الكمية غير صالحة';
    if (m == 'bad_op') return 'تعارض في العملية. أعد فتح الشاشة وحاول مجددًا';
    if (m == 'no_such_worker') return 'العامل غير موجود';
    if (m == 'no_such_product') return 'المنتج غير موجود';
    if (l.contains('bucket not found')) return 'مخزن الصور غير مفعّل. شغّل ملف migrate-004-photos.sql في Supabase';
    if (l.contains('mime') || l.contains('not supported')) return 'نوع الصورة غير مدعوم';
    if (e.status == 413 || l.contains('too large') || l.contains('maximum allowed size')) return 'الصورة كبيرة جدًا';
    if (l.contains('forbidden') || l.contains('permission denied') || l.contains('row-level') || e.status == 403) return 'هذا الحساب ليس المالك';
    if (l.contains('could not find the function') || l.contains('schema cache') || l.contains('does not exist')) return 'قاعدة البيانات ناقصة. شغّل ملفات الترحيل (migrate) في Supabase';
    if (e.status == 429) return 'طلبات كثيرة. انتظر قليلًا';
    if (l.contains('rate limit')) return 'طلبات كثيرة. انتظر قليلًا ثم أعد المحاولة';
    return 'خطأ: $m';
  }
  return 'خطأ غير متوقع';
}
