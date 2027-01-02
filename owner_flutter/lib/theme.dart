import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';

// ─────────────────────────────────────────────────────────────────────────
// هوية «مركز القيادة» — ثيم «الفحم»: لوحة عمليات رمادية داكنة هادئة،
// بطاقات رفيعة الحواف، وزر رئيسي بلون كريمي، وألوان دلالية (كهرماني/أحمر/أخضر/تركواز).
// هذا الملف يحلّ محلّ worker_flutter/lib/theme.dart في بناء تطبيق المالك فقط
// (نفس الاسم يُنسخ بعد ملفات العامل). واجهته العامة مطابقة تمامًا لنسخة العامل.
// ─────────────────────────────────────────────────────────────────────────
class C {
  static const Color bg = Color(0xFF0B0B0C);
  static const Color surface = Color(0xFF131314);
  static const Color surface2 = Color(0xFF1A1A1B);
  static const Color surface3 = Color(0xFF242425);

  // تنبيه: أسماء violet/violetL/glow محفوظة للتوافق مع كود العامل، وقيمها هنا كريمية.
  static const Color violet = Color(0xFFE6EBA6); // الكريمي الأساسي (تعبئة التمييز)
  static const Color violetL = Color(0xFFE6EBA6); // أيقونات ونصوص التمييز
  static const Color glow = Color(0xFFF1F5C4); // كريمي فاتح (إبراز)
  static const Color pink = Color(0xFFE08FB5);

  static const Color text = Color(0xFFF2F2EE);
  static const Color dim = Color(0xFF9C9C97);
  static const Color faint = Color(0xFF70706C);
  static const Color ok = Color(0xFF3DD68C);
  static const Color warn = Color(0xFFF5B740);
  static const Color bad = Color(0xFFF26D6D);
  static const Color line = Color(0x1FFFFFFF);

  /// لون النص/الأيقونات المرسومة فوق تعبئة العلامة (brand): داكن لأن التعبئة كريمية.
  static const Color onBrand = Color(0xFF16170E);

  // رموز إضافية خاصة بتطبيق المالك (لوحة العمليات).
  static const Color lime = Color(0xFFE6EBA6);
  static const Color limeD = Color(0xFFBFC47A);
  static const Color limeL = Color(0xFFF1F5C4);
  static const Color purple = Color(0xFF8B7AF0);
  static const Color orange = Color(0xFFF0935A);
  static const Color info = Color(0xFF29B6D3);

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Color(0xFFEDF1B4), Color(0xFFDDE397)],
  );
}

TextStyle tx(double size, {FontWeight w = FontWeight.w400, Color c = C.text, double? h, double? ls}) {
  final base = TextStyle(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);
  try {
    return GoogleFonts.getFont('Readex Pro', textStyle: base);
  } catch (_) {
    return base;
  }
}

ThemeData buildTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.surface,
    colorScheme: const ColorScheme.dark(
      primary: C.violet,
      onPrimary: C.onBrand,
      secondary: C.glow,
      onSecondary: C.onBrand,
      surface: C.surface,
      error: C.bad,
    ),
    dividerColor: C.line,
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: FxTransitions(),
      TargetPlatform.iOS: FxTransitions(),
    }),
    highlightColor: Colors.transparent,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.violetL, width: 1.2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
