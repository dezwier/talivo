import 'package:flutter/material.dart';

/// Centralized typography configuration for the app
/// Provides font scaling functionality to maintain consistent text sizing
class AppTypography {
  AppTypography._(); // Private constructor to prevent instantiation

  /// Font scale factor applied to all text in the app
  /// 0.9 = 10% smaller than default
  static const double fontScale = 0.9;

  /// Scales a font size by the font scale factor
  /// 
  /// Example:
  /// ```dart
  /// fontSize: AppTypography.scaleFontSize(24) // Returns 21.6
  /// ```
  static double scaleFontSize(double size) {
    return size * fontScale;
  }

  /// Material 3 default font sizes (used as fallback when theme doesn't specify)
  static const Map<String, double> _defaultFontSizes = {
    'displayLarge': 57.0,
    'displayMedium': 45.0,
    'displaySmall': 36.0,
    'headlineLarge': 32.0,
    'headlineMedium': 28.0,
    'headlineSmall': 24.0,
    'titleLarge': 22.0,
    'titleMedium': 16.0,
    'titleSmall': 14.0,
    'bodyLarge': 16.0,
    'bodyMedium': 14.0,
    'bodySmall': 12.0,
    'labelLarge': 14.0,
    'labelMedium': 12.0,
    'labelSmall': 11.0,
  };

  /// Scales a TextStyle, using default font size if not specified
  static TextStyle? _scaleTextStyle(TextStyle? style, String styleName) {
    if (style == null) return null;
    final baseFontSize = style.fontSize ?? _defaultFontSizes[styleName] ?? 14.0;
    return style.copyWith(fontSize: scaleFontSize(baseFontSize));
  }

  /// Creates a scaled TextTheme from a base TextTheme
  /// Applies the font scale factor to all text styles in the theme
  /// Uses Material 3 default font sizes as fallback when theme doesn't specify fontSize
  static TextTheme getScaledTextTheme(TextTheme baseTheme) {
    return TextTheme(
      displayLarge: _scaleTextStyle(baseTheme.displayLarge, 'displayLarge'),
      displayMedium: _scaleTextStyle(baseTheme.displayMedium, 'displayMedium'),
      displaySmall: _scaleTextStyle(baseTheme.displaySmall, 'displaySmall'),
      headlineLarge: _scaleTextStyle(baseTheme.headlineLarge, 'headlineLarge'),
      headlineMedium: _scaleTextStyle(baseTheme.headlineMedium, 'headlineMedium'),
      headlineSmall: _scaleTextStyle(baseTheme.headlineSmall, 'headlineSmall'),
      titleLarge: _scaleTextStyle(baseTheme.titleLarge, 'titleLarge'),
      titleMedium: _scaleTextStyle(baseTheme.titleMedium, 'titleMedium'),
      titleSmall: _scaleTextStyle(baseTheme.titleSmall, 'titleSmall'),
      bodyLarge: _scaleTextStyle(baseTheme.bodyLarge, 'bodyLarge'),
      bodyMedium: _scaleTextStyle(baseTheme.bodyMedium, 'bodyMedium'),
      bodySmall: _scaleTextStyle(baseTheme.bodySmall, 'bodySmall'),
      labelLarge: _scaleTextStyle(baseTheme.labelLarge, 'labelLarge'),
      labelMedium: _scaleTextStyle(baseTheme.labelMedium, 'labelMedium'),
      labelSmall: _scaleTextStyle(baseTheme.labelSmall, 'labelSmall'),
    );
  }
}

