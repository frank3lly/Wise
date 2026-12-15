import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

abstract final class AppTheme {
  static ThemeData get dark {
    return _build(
      brightness: Brightness.dark,
      background: AppColors.ink,
      foreground: AppColors.paper,
      border: AppColors.lineDark,
      muted: AppColors.muted,
    );
  }

  static ThemeData get light {
    return _build(
      brightness: Brightness.light,
      background: AppColors.paper,
      foreground: AppColors.ink,
      border: AppColors.lineLight,
      muted: AppColors.muted,
    );
  }

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color foreground,
    required Color border,
    required Color muted,
  }) {
    final ColorScheme scheme;
    if (brightness == Brightness.dark) {
      scheme = const ColorScheme.dark(
        primary: AppColors.paper,
        onPrimary: AppColors.ink,
        secondary: AppColors.muted,
        onSecondary: AppColors.ink,
        surface: AppColors.ink,
        onSurface: AppColors.paper,
        onSurfaceVariant: AppColors.muted,
        outline: AppColors.lineDark,
        outlineVariant: AppColors.lineDark,
      );
    } else {
      scheme = const ColorScheme.light(
        primary: AppColors.ink,
        onPrimary: AppColors.paper,
        secondary: AppColors.muted,
        onSecondary: AppColors.paper,
        surface: AppColors.paper,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.muted,
        outline: AppColors.lineLight,
        outlineVariant: AppColors.lineLight,
      );
    }

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: AppTypography.monoFamily,
      fontFamilyFallback: AppTypography.monoFallback,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );

    return base.copyWith(
      textTheme: AppTypography.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: AppBorders.width,
        space: AppBorders.width,
      ),
      iconTheme: IconThemeData(color: foreground, size: 20),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: background,
        elevation: 0,
        indicatorColor: border,
        indicatorShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.none)),
        ),
        selectedIconTheme: IconThemeData(color: foreground, size: 22),
        unselectedIconTheme: IconThemeData(color: muted, size: 22),
        selectedLabelTextStyle: AppTypography.meta.copyWith(color: foreground),
        unselectedLabelTextStyle: AppTypography.meta.copyWith(color: muted),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: background,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: foreground,
        unselectedItemColor: muted,
        selectedLabelStyle: AppTypography.meta,
        unselectedLabelStyle: AppTypography.meta,
        selectedIconTheme: IconThemeData(color: foreground, size: 20),
        unselectedIconTheme: IconThemeData(color: muted, size: 20),
        showSelectedLabels: true,
        showUnselectedLabels: true,
      ),
    );
  }
}
