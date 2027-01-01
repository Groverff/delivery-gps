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
  // الخلفيات: طبقات عميقة باردة مع لمسة دفء خفيفة.
  static const Color bg = Color(0xFF080A0F);
  static const Color surface = Color(0xFF10141B);
  static const Color surface2 = Color(0xFF171D26);
  static const Color surface3 = Color(0xFF202936);

  // ألوان الواجهة: بنفسجي أساسي، تركوازي للحالة النشطة، وألوان دلالية للتنبيه.
  static const Color violet = Color(0xFF8B72F8); // البنفسجي الأساسي
  static const Color violetL = Color(0xFFB19BFF); // إبراز بنفسجي فاتح
  static const Color glow = Color(0xFF63D7C5); // تركوازي مضيء
  static const Color pink = Color(0xFFE0489A);

  static const Color text = Color(0xFFF6F6F8);
  static const Color dim = Color(0xFFA2A2AE);
  static const Color faint = Color(0xFF54545F);
  static const Color ok = Color(0xFF34D399);
  static const Color warn = Color(0xFFFBBF24);
  static const Color bad = Color(0xFFF87171);
  static const Color line = Color(0x16FFFFFF);

  /// لون النص/الأيقونات فوق تدرج العلامة البنفسجي.
  static const Color onBrand = Color(0xFFF8F8FC);

  // رموز إضافية خاصة بتطبيق المالك (لوحة العمليات).
  static const Color lime = Color(0xFF9B83FF);
  static const Color limeD = Color(0xFF7056D9);
  static const Color limeL = Color(0xFFC5B8FF);
  static const Color purple = Color(0xFFA78BFA);
  static const Color orange = Color(0xFFFB923C);
  static const Color info = Color(0xFF60A5FA);

  // ألوان «الشفق» الخلفية: كتل ضوئية شاحبة تسبح خلف المحتوى.
  static const Color auroraLime = Color(0xFF7657E8);
  static const Color auroraViolet = Color(0xFF7657E8);
  static const Color auroraTeal = Color(0xFF168F88);

  // زجاج: تعبئات وحدود للألواح الشفافة.
  static const Color glassHi = Color(0x14FFFFFF);
  static const Color glassLo = Color(0x05FFFFFF);
  static const Color glassEdge = Color(0x24FFFFFF);

  // أنصاف أقطار موحّدة للمكوّنات الحديثة.
  static const double rS = 14;
  static const double rM = 20;
  static const double rL = 28;
  static const double rXL = 34;

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF9C83FF), Color(0xFF6650D9)],
  );

  /// تعبئة العلامة الخافتة لبلاطات الأيقونات والعناصر النشطة.
  static const LinearGradient brandSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF9C83FF), Color(0xFF765FE6)],
  );

  /// توهّج نصّي/شكلي من البنفسجي الفاتح إلى التركوازي.
  static const LinearGradient brandText = LinearGradient(
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
    colors: <Color>[Color(0xFFC8BCFF), Color(0xFF9C83FF), Color(0xFF63D7C5)],
  );

  /// تدرّج زجاجي داكن للألواح (ترويسات، قوائم).
  static const LinearGradient glassPanel = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Color(0xFF1A202A), Color(0xFF10141B)],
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
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(C.rM), borderSide: const BorderSide(color: C.violetL, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}
