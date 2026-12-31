import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';

/// هوية «نبض التوزيع»: ليل بنفسجي، وخط نبض حي يمرّ في كل شاشة.
class C {
  static const Color bg = Color(0xFF07030F);
  static const Color surface = Color(0xFF110A20);
  static const Color surface2 = Color(0xFF1A1030);
  static const Color surface3 = Color(0xFF241744);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color violetL = Color(0xFFA78BFA);
  static const Color glow = Color(0xFFC084FC);
  static const Color pink = Color(0xFFF472B6);
  static const Color text = Color(0xFFF3EEFF);
  static const Color dim = Color(0xFF9B8FBF);
  static const Color faint = Color(0xFF5F5480);
  static const Color ok = Color(0xFF34D399);
  static const Color warn = Color(0xFFFBBF24);
  static const Color bad = Color(0xFFF87171);
  static const Color line = Color(0x24FFFFFF);

  /// لون النص/الأيقونات المرسومة فوق تعبئة العلامة (brand): أبيض هنا، وداكن في هوية المالك.
  static const Color onBrand = Colors.white;

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF7C3AED), Color(0xFFC084FC)],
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
      secondary: C.glow,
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
