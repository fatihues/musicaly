import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Musicaly icin sade, Apple hissine yakin koyu tema.
abstract final class AppColors {
  static const Color background = Color(0xFF000000);
  static const Color backgroundAlt = Color(0xFF080808);
  static const Color surface = Color(0xFF111113);
  static const Color surfaceElevated = Color(0xFF1C1C1E);
  static const Color surfacePressed = Color(0xFF2C2C2E);
  static const Color navBar = Color(0xF0000000);

  static const Color accent = Color(0xFFFFFFFF);
  static const Color accentStrong = Color(0xFFFFFFFF);
  static const Color accentMuted = Color(0xFFBDBDC2);
  static const Color lime = Color(0xFFE5E5EA);
  static const Color cyan = Color(0xFFBDBDC2);
  static const Color blue = Color(0xFF0A84FF);
  static const Color magenta = Color(0xFFFF375F);
  static const Color amber = Color(0xFFFFD60A);

  static const Color border = Color(0xFF2C2C2E);
  static const Color borderBright = Color(0xFF48484A);
  static const Color textSecondary = Color(0xFFAEAEB2);
  static const Color textTertiary = Color(0xFF636366);
}

abstract final class AppRadii {
  static BorderRadius get card => BorderRadius.circular(14);
  static BorderRadius get control => BorderRadius.circular(16);
  static BorderRadius get sheet =>
      const BorderRadius.vertical(top: Radius.circular(24));
}

abstract final class AppShadows {
  static List<BoxShadow> glow(Color color, {double opacity = 0.26}) => [
    BoxShadow(
      color: color.withValues(alpha: opacity),
      blurRadius: 18,
      spreadRadius: -6,
      offset: const Offset(0, 6),
    ),
  ];
}

ThemeData buildMusicalyTheme({Color? seedColor}) {
  final accent = seedColor != null
      ? Color.lerp(seedColor, AppColors.accent, 0.72)!
      : AppColors.accent;
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    surface: AppColors.surface,
    primary: accent,
    secondary: AppColors.textSecondary,
    tertiary: AppColors.amber,
    onPrimary: Colors.black,
    onSurface: Colors.white,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: scheme,
    fontFamily: 'Roboto',
  );
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 22,
        fontWeight: FontWeight.w900,
        letterSpacing: 0,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface.withValues(alpha: 0.96),
      modalBackgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.sheet),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surfaceElevated,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.card),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: Colors.black,
        backgroundColor: Colors.white,
        disabledBackgroundColor: AppColors.surfacePressed,
        disabledForegroundColor: AppColors.textTertiary,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.control),
        textStyle: const TextStyle(fontWeight: FontWeight.w900),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.control),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.control),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surfaceElevated.withValues(alpha: 0.88),
      selectedColor: Colors.white.withValues(alpha: 0.14),
      checkmarkColor: Colors.white,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      secondaryLabelStyle: const TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.w800,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.control),
      side: const BorderSide(color: AppColors.border),
    ),
    dividerTheme: DividerThemeData(
      color: Colors.white.withValues(alpha: 0.08),
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceElevated.withValues(alpha: 0.9),
      border: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.control,
        borderSide: const BorderSide(color: AppColors.borderBright, width: 1.2),
      ),
      hintStyle: TextStyle(
        color: AppColors.textSecondary.withValues(alpha: 0.72),
        fontWeight: FontWeight.w600,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.textSecondary,
      textColor: Colors.white.withValues(alpha: 0.96),
      subtitleTextStyle: TextStyle(
        color: AppColors.textSecondary.withValues(alpha: 0.75),
        fontSize: 12,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.card),
    ),
    tabBarTheme: const TabBarThemeData(
      indicatorColor: Colors.white,
      labelColor: Colors.white,
      unselectedLabelColor: AppColors.textSecondary,
      labelStyle: TextStyle(fontWeight: FontWeight.w900),
      unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w700),
      dividerColor: Colors.transparent,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.12),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Colors.white,
      linearTrackColor: Color(0x22FFFFFF),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfacePressed,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.card),
      behavior: SnackBarBehavior.floating,
    ),
    splashColor: Colors.white.withValues(alpha: 0.08),
    highlightColor: Colors.white.withValues(alpha: 0.06),
  );
}
