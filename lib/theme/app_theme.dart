import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const background = Color(0xFFF5F7FB);
  static const surface = Color(0xFFFFFFFF);
  static const softGray = Color(0xFF9AA3B2);
  static const accentBlue = Color(0xFF356CF3);
  static const accentBlueLight = Color(0xFF7CA3FF);
  static const danger = Color(0xFFEF476F);
}

class AppGradients {
  static const adminBanner = LinearGradient(colors: [Color(0xFF356CF3), Color(0xFF6B9CFF)], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const avatar = LinearGradient(colors: [Color(0xFF7A6CFF), Color(0xFF49D0FF)]);
}

class AppTheme {
  static ThemeData light() {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.accentBlue,
        secondary: AppColors.accentBlueLight,
        surface: AppColors.surface,
        onSurface: Colors.black87,
      ),
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme).apply(bodyColor: Colors.black87),
      appBarTheme: AppBarTheme(backgroundColor: AppColors.surface, elevation: 0, iconTheme: const IconThemeData(color: Colors.black87), titleTextStyle: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black87)),
      cardTheme: const CardThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))), elevation: 6, shadowColor: Color(0x0F000000)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))))
    );
  }
  static final ThemeData theme = light();
}
