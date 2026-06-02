import 'package:flutter/material.dart';

class AppTheme {
  // Color Palette
  static const Color darkColor = Color(0xFF090C02);
  static const Color redColor = Color(0xFFA72608);
  static const Color greenLightColor = Color(0xFFBBC5AA);
  static const Color creamColor = Color(0xFFDDE2C6);
  static const Color whiteColor = Color(0xFFFFFFFF);

  // Text Colors
  static const Color textDark = darkColor;
  static const Color textLight = whiteColor;

  // Background Colors
  static const Color backgroundLight = creamColor;
  static const Color backgroundDark = darkColor;

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    primaryColor: redColor,
    scaffoldBackgroundColor: backgroundLight,
    colorScheme: ColorScheme.light(
      primary: redColor,
      secondary: greenLightColor,
      surface: whiteColor,
      error: redColor,
      onPrimary: whiteColor,
      onSecondary: darkColor,
      onSurface: darkColor,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: whiteColor,
      foregroundColor: darkColor,
      elevation: 0,
      centerTitle: true,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: redColor,
        foregroundColor: whiteColor,
        padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 2,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: whiteColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: greenLightColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: greenLightColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: redColor, width: 2),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: whiteColor,
      selectedItemColor: redColor,
      unselectedItemColor: greenLightColor,
      selectedLabelStyle: TextStyle(fontWeight: FontWeight.bold),
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
  );
}
