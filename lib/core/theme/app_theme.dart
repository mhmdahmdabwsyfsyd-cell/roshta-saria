import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  // Clinical Deep Slate & Obsidian Palette
  static const Color bgDeep = Color(0xFF07111D);
  static const Color bgMid = Color(0xFF0C1E33);
  static const Color bgClinicalTeal = Color(0xFF092726);

  // Realistic Medical Brand Accents
  static const Color primaryEmerald = Color(0xFF10B981);
  static const Color primaryEmeraldDeep = Color(0xFF059669);
  static const Color softMint = Color(0xFF6EE7B7);

  static const Color clinicalBlue = Color(0xFF38BDF8);
  static const Color royalSapphire = Color(0xFF2563EB);

  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color softAmber = Color(0xFFFCD34D);

  static const Color dangerRose = Color(0xFFF43F5E);
  static const Color cardSurface = Color(0xFF102236);
  static const Color cardElevated = Color(0xFF152C44);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFFCBD5E1);
  static const Color textMuted = Color(0xFF94A3B8);
}

class AppTheme {
  const AppTheme._();

  static ThemeData get darkTheme {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryEmerald,
      brightness: Brightness.dark,
      surface: AppColors.cardSurface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.bgDeep,
      colorScheme: baseScheme.copyWith(
        primary: AppColors.primaryEmerald,
        secondary: AppColors.clinicalBlue,
        tertiary: AppColors.warningAmber,
        surface: AppColors.cardSurface,
        error: AppColors.dangerRose,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: AppColors.textPrimary,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.2,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.cardElevated,
        contentTextStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.08),
        selectedColor: AppColors.primaryEmerald,
        labelStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
