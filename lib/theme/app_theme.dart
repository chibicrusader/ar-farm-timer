import 'package:flutter/material.dart';

import '../models/farm_item.dart';
import '../models/farm_timer.dart';

/// Warm tavern-oak & gilded-parchment palette (Fantasy-Cozy HUD).
class AppColors {
  static const background = Color(0xFF1A1410);
  static const surface = Color(0xFF241C16);
  static const surfaceHigh = Color(0xFF2E241C);
  static const borderWood = Color(0xFF3F3124);
  static const borderGold = Color(0x61D8A24A); // #D8A24A @ 38%

  static const gold = Color(0xFFD8A24A);
  static const goldBright = Color(0xFFF0C475);
  static const goldDim = Color(0xFF8E7B62);

  static const parchment = Color(0xFFF5EAD6);
  static const textSecondary = Color(0xFFC5B397);
  static const textMuted = Color(0xFF8E7B62);

  static const ready = Color(0xFF46C97B);
  static const growing = Color(0xFFE59A38);
  static const overdue = Color(0xFFE05A47);
  static const tagClimate = Color(0xFF68B5D8);

  static Color forStatus(TimerStatus s) => switch (s) {
    TimerStatus.growing => growing,
    TimerStatus.ready => ready,
    TimerStatus.overdue => overdue,
  };
}

/// Shared Fantasy-Cozy typography helpers.
class AppTypography {
  static const List<String> serifFallback = ['Georgia', 'Palatino Linotype', 'Times New Roman', 'serif'];

  static TextStyle display({
    double fontSize = 22,
    Color color = AppColors.parchment,
    FontWeight fontWeight = FontWeight.w700,
    double letterSpacing = 0.2,
  }) => TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: serifFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
  );
}

IconData categoryIcon(FarmCategory c) => switch (c) {
  FarmCategory.crops => Icons.grass,
  FarmCategory.trees => Icons.park,
  FarmCategory.livestock => Icons.pets,
  FarmCategory.other => Icons.category,
};

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.gold, brightness: Brightness.dark).copyWith(
    primary: AppColors.gold,
    onPrimary: AppColors.background,
    secondary: AppColors.goldBright,
    onSecondary: AppColors.background,
    surface: AppColors.surface,
    onSurface: AppColors.parchment,
    onSurfaceVariant: AppColors.textSecondary,
    surfaceContainerHighest: AppColors.surfaceHigh,
    outline: AppColors.borderWood,
    outlineVariant: AppColors.borderWood,
    error: AppColors.overdue,
    onError: AppColors.parchment,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.borderWood,
    dividerTheme: const DividerThemeData(color: AppColors.borderWood, thickness: 1, space: 1),
    textTheme: base.textTheme.apply(bodyColor: AppColors.parchment, displayColor: AppColors.parchment),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.goldBright,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      shape: const Border(bottom: BorderSide(color: AppColors.borderWood)),
      titleTextStyle: AppTypography.display(fontSize: 19, color: AppColors.goldBright, letterSpacing: 0.4),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderWood),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.borderWood),
      ),
      titleTextStyle: AppTypography.display(fontSize: 20, color: AppColors.goldBright),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.background,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.parchment,
        backgroundColor: AppColors.surfaceHigh,
        side: const BorderSide(color: AppColors.borderWood),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.goldBright,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.surfaceHigh;
          return AppColors.surface;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.parchment;
          return AppColors.textMuted;
        }),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.borderWood)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.textMuted),
      prefixIconColor: AppColors.goldDim,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.borderWood),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.borderWood),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.background,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.gold.withValues(alpha: 0.18),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return IconThemeData(color: active ? AppColors.goldBright : AppColors.textMuted, size: 22);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return TextStyle(
          color: active ? AppColors.goldBright : AppColors.textMuted,
          fontSize: 12,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.gold.withValues(alpha: 0.18),
      selectedIconTheme: const IconThemeData(color: AppColors.goldBright),
      unselectedIconTheme: const IconThemeData(color: AppColors.textMuted),
      selectedLabelTextStyle: const TextStyle(color: AppColors.goldBright, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: const TextStyle(color: AppColors.textMuted, fontWeight: FontWeight.w500),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderWood),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: const TextStyle(color: AppColors.parchment),
      actionTextColor: AppColors.goldBright,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderGold),
      ),
    ),
  );
}
