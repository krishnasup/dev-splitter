import 'package:flutter/material.dart';

class WhiteholeColors {
  WhiteholeColors._();

  static const Color abyss = Color(0xFF06070C);
  static const Color obsidian = Color(0xFF0D101A);
  static const Color surface = Color(0xFF131826);
  static const Color surfaceElevated = Color(0xFF1A2033);
  static const Color border = Color(0xFF252D44);

  static const Color whiteGold = Color(0xFFF6E2B3);
  static const Color iceCyan = Color(0xFF78E6FF);
  static const Color nebulaViolet = Color(0xFF9C7BFF);
  static const Color emerald = Color(0xFF4CE5A5);
  static const Color crimson = Color(0xFFFF5C7A);

  static const Color textPrimary = Color(0xFFF4F7FF);
  static const Color textSecondary = Color(0xFF9BA6C1);
  static const Color textMuted = Color(0xFF5D6782);
}

class WhiteholeTheme {
  WhiteholeTheme._();

  static ThemeData build() {
    const baseScheme = ColorScheme.dark(
      primary: WhiteholeColors.iceCyan,
      secondary: WhiteholeColors.whiteGold,
      surface: WhiteholeColors.obsidian,
      error: WhiteholeColors.crimson,
      onPrimary: WhiteholeColors.abyss,
      onSecondary: WhiteholeColors.abyss,
      onSurface: WhiteholeColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: WhiteholeColors.abyss,
      fontFamilyFallback: const ['SF Pro Display', 'Inter', 'Roboto'],
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: WhiteholeColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 3.0,
        ),
      ),
      cardTheme: CardThemeData(
        color: WhiteholeColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: WhiteholeColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: WhiteholeColors.surface,
        hintStyle: const TextStyle(color: WhiteholeColors.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: WhiteholeColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: WhiteholeColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: WhiteholeColors.iceCyan, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: WhiteholeColors.surfaceElevated,
        contentTextStyle: const TextStyle(color: WhiteholeColors.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: WhiteholeColors.border),
        ),
      ),
    );
  }
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  double value = bytes.toDouble();
  int idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return '${value.toStringAsFixed(idx == 0 ? 0 : 1)} ${units[idx]}';
}

String formatDurationMs(int ms) {
  if (ms <= 0) return '00:00';
  final totalSec = (ms / 1000).round();
  final hours = totalSec ~/ 3600;
  final minutes = (totalSec % 3600) ~/ 60;
  final seconds = totalSec % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }
  return '${two(minutes)}:${two(seconds)}';
}
