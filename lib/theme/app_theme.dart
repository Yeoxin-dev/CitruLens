import 'package:flutter/material.dart';

class CitruColors {
  static const Color background = Color(0xFFF7F6F1);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceWarm = Color(0xFFF1EFE8);
  static const Color border = Color(0xFFE5E1D6);

  static const Color forest = Color(0xFF143829);
  static const Color forestDark = Color(0xFF0E291E);
  static const Color emerald = Color(0xFF1F6E4E);
  static const Color emeraldSoft = Color(0xFFE6F4EE);

  static const Color citrus = Color(0xFFF06A1A);
  static const Color citrusSoft = Color(0xFFFFEFE4);
  static const Color amber = Color(0xFFD97706);
  static const Color amberSoft = Color(0xFFFEF3C7);

  static const Color danger = Color(0xFFC83E2B);
  static const Color dangerSoft = Color(0xFFFEE2E2);

  static const Color ink = Color(0xFF17221C);
  static const Color inkMuted = Color(0xFF5A6860);
  static const Color inkLight = Color(0xFF88948D);
}

class CitruTheme {
  static ThemeData light() {
    const fontFamily = 'PlusJakartaSans';
    final colorScheme = ColorScheme.fromSeed(
      seedColor: CitruColors.forest,
      primary: CitruColors.forest,
      secondary: CitruColors.citrus,
      surface: CitruColors.surface,
      error: CitruColors.danger,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: CitruColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: CitruColors.background,
        foregroundColor: CitruColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: CitruColors.ink,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: CitruColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: CitruColors.border, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: CitruColors.surface,
        indicatorColor: CitruColors.emeraldSoft,
        elevation: 0,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? CitruColors.forest : CitruColors.inkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? CitruColors.forest : CitruColors.inkMuted,
            size: 24,
          );
        }),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: CitruColors.citrus,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: CitruColors.forest,
          side: const BorderSide(color: CitruColors.border, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: CitruColors.forest,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
