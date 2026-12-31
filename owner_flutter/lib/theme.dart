import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';

// ─────────────────────────────────────────────────────────────────────────
// هوية «مركز القيادة»: لوحة عمليات سوداء بلمسة ليموني.
// هذا الملف يحلّ محلّ worker_flutter/lib/theme.dart في بناء تطبيق المالك فقط
// (نفس الاسم يُنسخ بعد ملفات العامل). واجهته العامة مطابقة تمامًا لنسخة العامل.
// ─────────────────────────────────────────────────────────────────────────
class C {
  static const Color bg = Color(0xFF09090B);
  static const Color surface = Color(0xFF111114);
  static const Color surface2 = Color(0xFF16161A);
  static const Color surface3 = Color(0xFF1C1C21);

  // تنبيه: أسماء violet/violetL/glow محفوظة للتوافق مع كود العامل، وقيمها هنا ليموني.
  static const Color violet = Color(0xFFC7F23B); // الليموني الأساسي (تعبئة التمييز)
  static const Color violetL = Color(0xFFC7F23B); // أيقونات ونصوص التمييز
  static const Color glow = Color(0xFFDDF871); // ليموني فاتح (إبراز)
  static const Color pink = Color(0xFFE0489A);

  static const Color text = Color(0xFFF4F4F5);
  static const Color dim = Color(0xFFA1A1AA);
  static const Color faint = Color(0xFF52525B);
  static const Color ok = Color(0xFF34D399);
  static const Color warn = Color(0xFFFBBF24);
  static const Color bad = Color(0xFFF87171);
  static const Color line = Color(0x1AFFFFFF);

  /// لون النص/الأيقونات المرسومة فوق تعبئة العلامة (brand): داكن لأن التعبئة ليمونية.
  static const Color onBrand = Color(0xFF0B0B0D);

  // رموز إضافية خاصة بتطبيق المالك (لوحة العمليات).
  static const Color lime = Color(0xFFC7F23B);
  static const Color limeD = Color(0xFF8FBF1F);
  static const Color limeL = Color(0xFFDDF871);
  static const Color purple = Color(0xFFA78BFA);
  static const Color orange = Color(0xFFFB923C);
  static const Color info = Color(0xFF60A5FA);

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFFC7F23B), Color(0xFF9DCC24)],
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
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.violetL, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
