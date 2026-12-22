import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  static const orange = Color(0xFFFF8A00);
  static const black = Color(0xFF111111);
  static const dark = Color(0xFF171717);
  static const white = Color(0xFFFFFFFF);
  static const light = Color(0xFFF7F7F7);
  static const lightOrange = Color(0xFFFFF0DC);
  static const green = Color(0xFF16A36A);
  static const red = Color(0xFFE5484D);
  static const blue = Color(0xFF3986F7);
  static const purple = Color(0xFF8957E5);
  static const muted = Color(0xFF6B7280);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: AppColors.orange,
    onPrimary: Colors.white,
    secondary: AppColors.black,
    onSecondary: Colors.white,
    error: AppColors.red,
    onError: Colors.white,
    surface: dark ? AppColors.dark : Colors.white,
    onSurface: dark ? Colors.white : AppColors.black,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? AppColors.black : AppColors.light,
    appBarTheme: AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
    ),
    dividerColor: dark ? Colors.white12 : const Color(0xFFE8E8E8),
    cardTheme: CardThemeData(
      color: dark ? AppColors.dark : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF222222) : const Color(0xFFF4F4F4),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      indicatorColor: AppColors.lightOrange,
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

bool isMobile(BuildContext context) => MediaQuery.sizeOf(context).width < 720;
bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= 1100;
