import 'package:flutter/material.dart';

import 'models/food_item.dart';

/// One dark theme, no light mode. This app is used at the dinner table and at 7am;
/// dark is easier in both, and a single theme is one less thing to maintain.
class AppTheme {
  static const bg = Color(0xFF12141A);
  static const surface = Color(0xFF1B1E26);
  static const surfaceHigh = Color(0xFF242833);
  static const border = Color(0xFF2E3440);

  static const text = Color(0xFFE8EAF0);
  static const textDim = Color(0xFF98A0B3);

  static const accent = Color(0xFF6EA8FE);

  // Macro colours. Used consistently on every ring, bar and legend in the app, so a
  // colour always means the same macro wherever it appears.
  static const kcalColor = Color(0xFFE8EAF0);
  static const proteinColor = Color(0xFF6EA8FE);
  static const carbColor = Color(0xFFF5C86B);
  static const fatColor = Color(0xFFF08A72);
  static const fibreColor = Color(0xFF7BD8A4);

  static const good = Color(0xFF7BD8A4);
  static const warn = Color(0xFFF5C86B);
  static const bad = Color(0xFFF08A72);

  static Color forConfidence(Confidence c) => switch (c) {
        Confidence.high => good,
        Confidence.medium => warn,
        Confidence.low => bad,
      };

  /// Deliberately distinct from the confidence colours: source is a factual statement
  /// about where a number came from, not a judgement about how good it is.
  static Color forSource(FoodSource s) => switch (s) {
        FoodSource.library => accent,
        FoodSource.label => const Color(0xFF9F86E8),
        FoodSource.estimate => textDim,
      };

  static ThemeData build() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        surface: surface,
        onSurface: text,
        error: bad,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: border),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: const TextStyle(color: textDim),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: accent.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: bg,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? accent.withValues(alpha: 0.20)
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent : textDim,
          ),
          side: WidgetStateProperty.all(const BorderSide(color: border)),
        ),
      ),
      dividerColor: border,
    );
  }
}
