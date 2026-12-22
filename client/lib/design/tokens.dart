import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const Color ink = Color(0xFF000000);
  static const Color paper = Color(0xFFFFFFFF);
  static const Color muted = Color(0xFF8A8A8A);
  static const Color lineDark = Color(0xFF262626);
  static const Color lineLight = Color(0xFFD8D8D8);
  static const Color surfaceDark = Color(0xFF0A0A0A);
  static const Color stone = Color(0xFF4B4B4B);
  static const Color sepia = Color(0xFFF3E9D6);

  static const Color highlightYellow = Color(0xFFF2C94C);
  static const Color highlightGreen = Color(0xFF6FCF97);
  static const Color highlightBlue = Color(0xFF56CCF2);
  static const Color highlightPink = Color(0xFFF28DB2);
  static const Color highlightRed = Color(0xFFEB5757);
}

abstract final class AppSpacing {
  static const double space4 = 4;
  static const double space8 = 8;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space24 = 24;
  static const double space32 = 32;
  static const double space48 = 48;
  static const double space64 = 64;
  static const double space96 = 96;
  static const double space128 = 128;
}

abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 320);
  static const Cubic curve = Cubic(0.2, 0.7, 0.3, 1);
}

abstract final class AppRadii {
  static const double none = 0;
  static const double small = 2;
}

abstract final class AppBorders {
  static const double width = 1;
}

abstract final class AppBreakpoints {
  static const double compact = 0;
  static const double medium = 720;
  static const double wide = 1100;
}

abstract final class AppTypography {
  static const String monoFamily = 'IBMPlexMono';
  static const List<String> monoFallback = <String>[
    'Consolas',
    'Courier New',
    'monospace',
  ];

  static const String readingFamily = 'Literata';
  static const List<String> readingFallback = <String>[
    'Georgia',
    'Times New Roman',
    'serif',
  ];

  static const TextStyle display = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 46,
    height: 1.05,
    fontWeight: FontWeight.w500,
    letterSpacing: -1.2,
  );

  static const TextStyle h1 = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 32,
    height: 1.1,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.8,
  );

  static TextStyle displayHero({double fontSize = 64}) {
    return display.copyWith(
      fontSize: fontSize,
      height: 0.95,
      letterSpacing: -2.2,
    );
  }

  static const TextStyle h2 = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 24,
    height: 1.2,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.3,
  );

  static const TextStyle h3 = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle body = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 14,
    height: 1.55,
  );

  static const TextStyle small = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 12,
    height: 1.5,
  );

  static const TextStyle meta = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 10,
    height: 1.4,
    letterSpacing: 1.2,
  );

  static const TextStyle micro = TextStyle(
    fontFamily: monoFamily,
    fontFamilyFallback: monoFallback,
    fontSize: 9,
    height: 1.4,
    letterSpacing: 1.4,
  );

  static const TextStyle bookTitle = TextStyle(
    fontFamily: readingFamily,
    fontFamilyFallback: readingFallback,
    fontSize: 19,
    height: 1.3,
    fontWeight: FontWeight.w400,
  );

  static TextTheme get textTheme => const TextTheme(
    displayLarge: display,
    headlineLarge: h1,
    headlineMedium: h2,
    titleLarge: h2,
    titleMedium: h3,
    bodyLarge: body,
    bodyMedium: body,
    bodySmall: small,
    labelLarge: small,
    labelMedium: meta,
    labelSmall: micro,
  );
}
