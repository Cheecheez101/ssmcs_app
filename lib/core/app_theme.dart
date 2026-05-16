import 'package:flutter/material.dart';

class AppColors {
  // Primary colors
  static const Color shopGreen = Color(0xFF28A745); // Soft, eco-friendly green
  static const Color shopGreenLight =
      Color(0xFF4CAF50); // Lighter variant for gradients
  static const Color accentOrange =
      Color(0xFFFF9800); // Warm accent for highlights
  static const Color calmBlue = Color(0xFF2196F3); // Secondary info color

  // Alert & feedback
  static const Color alertRed = Color(0xFFB71C1C);
  static const Color successGreen = Color(0xFF4CAF50);

  // Neutrals - updated for better readability
  static const Color cardGrey =
      Color(0xFFF0F0F0); // Softer neutral grey for cards
  static const Color borderGrey = Color(0xFFE8E8E8); // Slightly softer borders
  static const Color textGrey =
      Color(0xFF666666); // Medium grey for secondary text
  static const Color textCharcoal =
      Color(0xFF333333); // Charcoal for primary text (high contrast)
  static const Color backgroundLight =
      Color(0xFFFAFAFA); // Very light background
}

class AppFormatters {
  static String currency(double value) {
    final isNegative = value < 0;
    final absolute = value.abs().toStringAsFixed(2);
    final parts = absolute.split('.');
    final whole = parts.first;
    final decimals = parts.last;
    final buffer = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(whole[i]);
    }
    return '${isNegative ? '-' : ''}KES ${buffer}.$decimals';
  }

  static String dateLabel(DateTime date) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
  }

  static String timeLabel(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static bool isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }
}

final ThemeData appTheme = _buildAppTheme();

ThemeData _buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.shopGreen,
    primary: AppColors.shopGreen,
    secondary: AppColors.accentOrange,
    surface: Colors.white,
  );
  return ThemeData(
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.backgroundLight,
    useMaterial3: true,
    fontFamily: null,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textTheme: const TextTheme(
      headlineLarge:
          TextStyle(fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      headlineMedium:
          TextStyle(fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      headlineSmall:
          TextStyle(fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      titleLarge:
          TextStyle(fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      titleMedium:
          TextStyle(fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      bodyLarge:
          TextStyle(fontWeight: FontWeight.w400, color: AppColors.textCharcoal),
      bodyMedium:
          TextStyle(fontWeight: FontWeight.w400, color: AppColors.textGrey),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.cardGrey,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.borderGrey),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.borderGrey),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.shopGreen, width: 1.4),
      ),
      labelStyle: const TextStyle(color: AppColors.textGrey),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.borderGrey, width: 0.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        backgroundColor: AppColors.shopGreen,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        foregroundColor: AppColors.shopGreen,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: const BorderSide(color: AppColors.borderGrey, width: 1.5),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.all(12),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.textCharcoal,
      surfaceTintColor: Colors.white,
      elevation: 1,
      shadowColor: Colors.black12,
      centerTitle: false,
      titleSpacing: 16,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.backgroundLight,
      selectedColor: AppColors.shopGreen.withValues(alpha: 0.15),
      labelStyle: const TextStyle(
          fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      secondaryLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600, color: AppColors.textCharcoal),
      side: const BorderSide(color: AppColors.borderGrey, width: 0.8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
  );
}
