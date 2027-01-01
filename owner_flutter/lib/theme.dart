import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';

// ─────────────────────────────────────────────────────────────────────────
// هوية «مركز القيادة» — الجيل الثاني (تحديث fix13):
// لوحة عمليات داكنة عميقة بأجواء «شفق» (aurora) خافتة، وزجاج متدرّج،
// ولمسة ليمونية نابضة. الواجهة العامة (أسماء C وtx وbuildTheme) مطابقة
// لنسخة العامل حتى تظل الملفات المشتركة (widgets/fx/pulse) تعمل كما هي.
// ─────────────────────────────────────────────────────────────────────────
class C {
  // طبقات الفحم: خلفية شبه سوداء مع أسطح مرتفعة واضحة.
  static const Color bg = Color(0xFF080A10);
  static const Color surface = Color(0xFF10131C);
  static const Color surface2 = Color(0xFF171B27);
  static const Color surface3 = Color(0xFF202637);

  // هوية VENDORA التشغيلية: بنفسجي أساسي + تركوازي للمؤشرات الإيجابية.
  static const Color violet = Color(0xFF7657E8);
  static const Color violetL = Color(0xFFA99AFB);
  static const Color glow = Color(0xFF66E0D0);
  static const Color pink = Color(0xFFE879B8);

  static const Color text = Color(0xFFF4F5FA);
  static const Color dim = Color(0xFFA4AABD);
  static const Color faint = Color(0xFF687086);
  static const Color ok = Color(0xFF45D6A5);
  static const Color warn = Color(0xFFF2B95E);
  static const Color bad = Color(0xFFFF747E);
  static const Color line = Color(0x1FFFFFFF);

  // أسماء التوافق القديمة باقية كي لا تنكسر الشاشات المشتركة.
  static const Color onBrand = Color(0xFFF8F8FF);
  static const Color lime = Color(0xFF42CFC0);
  static const Color limeD = Color(0xFF168D87);
  static const Color limeL = Color(0xFF9AEDE3);
  static const Color purple = Color(0xFF9B8AFB);
  static const Color orange = Color(0xFFF2A65A);
  static const Color info = Color(0xFF69A8F8);

  static const Color auroraLime = Color(0xFF2C9D9B);
  static const Color auroraViolet = Color(0xFF7156D9);
  static const Color auroraTeal = Color(0xFF168D87);

  static const Color glassHi = Color(0x14FFFFFF);
  static const Color glassLo = Color(0x05FFFFFF);
  static const Color glassEdge = Color(0x24FFFFFF);

  static const double rS = 14;
  static const double rM = 20;
  static const double rL = 28;
  static const double rXL = 34;

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF8066F2), Color(0xFF3C9EAA)],
  );

  static const LinearGradient brandSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF7258D8), Color(0xFF287F87)],
  );

  static const LinearGradient brandText = LinearGradient(
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
    colors: <Color>[Color(0xFFC2B8FF), Color(0xFF8C7AF1), Color(0xFF73DCCF)],
  );

  static const LinearGradient glassPanel = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Color(0xFF1B2030), Color(0xFF10131C)],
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
    // حوارات زجاجية بزوايا كبيرة.
    dialogTheme: DialogThemeData(
      backgroundColor: C.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(C.rL), side: const BorderSide(color: C.glassEdge)),
      titleTextStyle: tx(18, w: FontWeight.w700),
      contentTextStyle: tx(13.5, c: C.dim, h: 1.5),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(C.rXL))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.surface3,
      contentTextStyle: tx(13.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(C.rM), side: const BorderSide(color: C.glassEdge)),
      elevation: 0,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: C.surface3, borderRadius: BorderRadius.circular(C.rS), border: Border.all(color: C.glassEdge)),
      textStyle: tx(11.5, c: C.dim),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(C.rM), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(C.rM), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(C.rM), borderSide: const BorderSide(color: C.glow, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
