import 'package:flutter/material.dart';

/// Centralized color configuration for the app
/// All colors use grey tones instead of blue
class AppColors {
  AppColors._(); // Private constructor to prevent instantiation

  // Grey tones for light theme
  static const Color lightPrimary = Color(0xFF424242); // Dark grey for top bars and selected states
  static const Color lightOnPrimary = Colors.white;
  static const Color lightPrimaryContainer = Color(0xFFBDBDBD); // Medium grey for selected chips (darker than before)
  static const Color lightOnPrimaryContainer = Color(0xFF212121); // Very dark grey
  static const Color lightSecondary = Color(0xFF757575); // Slightly lighter grey
  static const Color lightOnSecondary = Colors.white;
  static const Color lightSecondaryContainer = Color(0xFFF5F5F5); // Very light grey
  static const Color lightOnSecondaryContainer = Color(0xFF424242);
  static const Color lightTertiary = Color(0xFF9E9E9E); // Lighter grey
  static const Color lightOnTertiary = Colors.white;
  static const Color lightTertiaryContainer = Color(0xFFFAFAFA); // Almost white grey
  static const Color lightOnTertiaryContainer = Color(0xFF424242);
  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Colors.white;
  static const Color lightErrorContainer = Color(0xFFFFDAD6);
  static const Color lightOnErrorContainer = Color(0xFF410002);
  static const Color lightSurface = Color.fromARGB(255, 255, 255, 255);
  static const Color lightOnSurface = Color(0xFF1C1B1F);
  static const Color lightSurfaceVariant = Color.fromARGB(255, 234, 234, 234);
  static const Color lightOnSurfaceVariant = Color(0xFF49454F);
  static const Color lightOutline = Color(0xFF79747E);
  static const Color lightOutlineVariant = Color.fromARGB(255, 210, 210, 210);
  static const Color lightShadow = Color(0xFF000000);
  static const Color lightScrim = Color(0xFF000000);
  static const Color lightInverseSurface = Color(0xFF313033);
  static const Color lightOnInverseSurface = Color.fromARGB(255, 243, 243, 243);
  static const Color lightInversePrimary = Color(0xFF9E9E9E);
  static const Color lightBackground = Color.fromARGB(255, 245, 245, 245); // Darker background behind cards

  /// Darker background for selected item in bottom nav (light theme)
  static const Color lightNavBarIndicator = Color.fromARGB(255, 214, 214, 214);
  /// Darker background for selected item in bottom nav (dark theme)
  static const Color darkNavBarIndicator = Color.fromARGB(255, 86, 86, 86);

  // Grey tones for dark theme
  static const Color darkPrimary = Color(0xFF757575); // Medium grey for dark theme top bars
  static const Color darkOnPrimary = Colors.white;
  static const Color darkPrimaryContainer = Color(0xFF616161); // Medium grey for selected chips (lighter for better visibility)
  static const Color darkOnPrimaryContainer = Color(0xFFE0E0E0); // Light grey
  static const Color darkSecondary = Color(0xFFBDBDBD); // Light grey
  static const Color darkOnSecondary = Color(0xFF1C1C1C);
  static const Color darkSecondaryContainer = Color(0xFF424242);
  static const Color darkOnSecondaryContainer = Color(0xFFE0E0E0);
  static const Color darkTertiary = Color(0xFFE0E0E0); // Very light grey
  static const Color darkOnTertiary = Color(0xFF1C1C1C);
  static const Color darkTertiaryContainer = Color(0xFF616161);
  static const Color darkOnTertiaryContainer = Color(0xFFE0E0E0);
  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkOnError = Color(0xFF690005);
  static const Color darkErrorContainer = Color(0xFF93000A);
  static const Color darkOnErrorContainer = Color(0xFFFFDAD6);
  static const Color darkSurface = Color(0xFF1C1B1F);
  static const Color darkOnSurface = Color(0xFFE6E1E5);
  static const Color darkSurfaceVariant = Color(0xFF49454F);
  static const Color darkOnSurfaceVariant = Color(0xFFCAC4D0);
  static const Color darkOutline = Color(0xFF938F99);
  static const Color darkOutlineVariant = Color(0xFF49454F);
  static const Color darkShadow = Color(0xFF000000);
  static const Color darkScrim = Color(0xFF000000);
  static const Color darkInverseSurface = Color(0xFFE6E1E5);
  static const Color darkOnInverseSurface = Color(0xFF313033);
  static const Color darkInversePrimary = Color(0xFF616161);
  static const Color darkBackground = Color(0xFF121212); // Darker background behind cards

  /// Light theme color scheme with grey tones
  static ColorScheme lightColorScheme = const ColorScheme(
    brightness: Brightness.light,
    primary: lightPrimary,
    onPrimary: lightOnPrimary,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: lightSecondary,
    onSecondary: lightOnSecondary,
    secondaryContainer: lightSecondaryContainer,
    onSecondaryContainer: lightOnSecondaryContainer,
    tertiary: lightTertiary,
    onTertiary: lightOnTertiary,
    tertiaryContainer: lightTertiaryContainer,
    onTertiaryContainer: lightOnTertiaryContainer,
    error: lightError,
    onError: lightOnError,
    errorContainer: lightErrorContainer,
    onErrorContainer: lightOnErrorContainer,
    surface: lightSurface,
    onSurface: lightOnSurface,
    surfaceContainerHighest: lightSurfaceVariant,
    onSurfaceVariant: lightOnSurfaceVariant,
    outline: lightOutline,
    outlineVariant: lightOutlineVariant,
    shadow: lightShadow,
    scrim: lightScrim,
    inverseSurface: lightInverseSurface,
    onInverseSurface: lightOnInverseSurface,
    inversePrimary: lightInversePrimary,
  );

  /// Dark theme color scheme with grey tones
  static ColorScheme darkColorScheme = const ColorScheme(
    brightness: Brightness.dark,
    primary: darkPrimary,
    onPrimary: darkOnPrimary,
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: darkSecondary,
    onSecondary: darkOnSecondary,
    secondaryContainer: darkSecondaryContainer,
    onSecondaryContainer: darkOnSecondaryContainer,
    tertiary: darkTertiary,
    onTertiary: darkOnTertiary,
    tertiaryContainer: darkTertiaryContainer,
    onTertiaryContainer: darkOnTertiaryContainer,
    error: darkError,
    onError: darkOnError,
    errorContainer: darkErrorContainer,
    onErrorContainer: darkOnErrorContainer,
    surface: darkSurface,
    onSurface: darkOnSurface,
    surfaceContainerHighest: darkSurfaceVariant,
    onSurfaceVariant: darkOnSurfaceVariant,
    outline: darkOutline,
    outlineVariant: darkOutlineVariant,
    shadow: darkShadow,
    scrim: darkScrim,
    inverseSurface: darkInverseSurface,
    onInverseSurface: darkOnInverseSurface,
    inversePrimary: darkInversePrimary,
  );
}

