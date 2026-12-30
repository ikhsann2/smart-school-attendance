import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xFF38A7F5);
  static const sky = Color(0xFF87CEEB);
  static const light = Color(0xFFEAF6FF);
  static const deep = Color(0xFF1769AA);
  static const text = Color(0xFF1D2939);
  static const muted = Color(0xFF667085);
  static const success = Color(0xFF16A36A);
  static const warning = Color(0xFFE5A000);
  static const danger = Color(0xFFE5484D);
  /// Tanpa keterangan; dibedakan dari merah milik status sakit.
  static const absent = Color(0xFF475467);
  static const line = Color(0xFFDCE8F2);
  /// Tinta cap dan merah bendera.
  static const ink = Color(0xFFC8343C);
  static const paper = Color(0xFFFFFBF1);
  static const cardLine = Color(0xFFD9CDB4);
  static const neutral = Color(0xFF98A2B3);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
    // Biru tua dipakai untuk tombol agar teks putih tetap mudah dibaca.
    primary: AppColors.deep,
    onPrimary: Colors.white,
    secondary: AppColors.primary,
    surface: Colors.white,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.muted,
    error: AppColors.danger,
    outlineVariant: AppColors.line,
  );
  final radius = BorderRadius.circular(12);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: 'PlusJakartaSans', color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w700),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: RoundedRectangleBorder(borderRadius: radius)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: RoundedRectangleBorder(borderRadius: radius)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.line)),
    ),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: AppColors.light, indicatorColor: AppColors.sky),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
