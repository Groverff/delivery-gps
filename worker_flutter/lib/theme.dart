import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';

/// هوية «نبض التوزيع» — ثيم «الفحم»: رمادي داكن هادئ وبطاقات رفيعة الحواف
/// وزر رئيسي كريمي، والنبض الحي يمرّ في كل شاشة بخط كريمي رفيع.
class C {
  static const Color bg = Color(0xFF0B0B0C);
  static const Color surface = Color(0xFF131314);
  static const Color surface2 = Color(0xFF1A1A1B);
  static const Color surface3 = Color(0xFF242425);
  static const Color violet = Color(0xFFE6EBA6);
  static const Color violetL = Color(0xFFE6EBA6);
  static const Color glow = Color(0xFFF1F5C4);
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
