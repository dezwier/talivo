import 'package:flutter/material.dart';

/// Centralized typography configuration for the app
/// Provides font scaling functionality to maintain consistent text sizing
class AppTypography {
  AppTypography._(); // Private constructor to prevent instantiation

  /// The word being learned (card titles, phrases): EB Garamond (SIL OFL), static cuts
  /// of the variable font, drawn 17% larger than stock (units per em 855 instead of
  /// 1000) so a word is as wide as it was in TT Ramillas. Latin incl. Vietnamese,
  /// Cyrillic and Greek.
  static const String wordFontFamily = 'EB Garamond';

  /// Cap height of [wordFontFamily] per em (650 / 855 units): the flag before a word
  /// is centred on it. The export's CSS (`--cap-middle` in _card_styles.html) uses half.
  static const double wordFontCapHeight = 0.76;

  /// IPA (and the word info after it on the same line): Charis SIL (SIL OFL), which has
  /// every IPA sign and sits well under the word font.
  static const String ipaFontFamily = 'Charis SIL';

  /// Breakpoint for wide screens (same as used in app.dart)
  static const double wideScreenBreakpoint = 1024.0;

  /// Font scale factor for small screens (10% smaller than default)
  static const double smallScreenFontScale = 1;

  /// Font scale factor for wide screens (no scaling)
  static const double wideScreenFontScale = 1.0;

  /// Relative font scale factor applied together with the device's font size setting.
  /// Multiply with device text scale; change this to make all app text relatively
  /// larger or smaller (e.g. 0.9 or 1.1). 1.0 = no relative adjustment.
  static const double relativeFontScaleFactor = 0.95;

  /// Gets the font scale factor based on screen width
  /// Returns 1.0 for wide screens (>= 1024px), 0.9 for smaller screens
  static double getFontScale(double screenWidth) {
    return screenWidth >= wideScreenBreakpoint 
        ? wideScreenFontScale 
        : smallScreenFontScale;
  }

  /// Gets the font scale factor from BuildContext using MediaQuery
  /// Returns 1.0 for wide screens (>= 1024px), 0.9 for smaller screens
  /// Use this in widgets to get the responsive scale for hardcoded font sizes
  static double getFontScaleFromContext(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    return getFontScale(screenWidth);
  }

  /// Scales a font size by the font scale factor
  /// Uses the provided scale, or defaults to small screen scale if not provided
  /// 
  /// Example:
  /// ```dart
  /// fontSize: AppTypography.scaleFontSize(24) // Returns 21.6 (with default 0.9 scale)
  /// fontSize: AppTypography.scaleFontSize(24, scale: 1.0) // Returns 24.0
  /// ```
  static double scaleFontSize(double size, {double? scale}) {
    final effectiveScale = scale ?? smallScreenFontScale;
    return size * effectiveScale;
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
  static TextStyle? _scaleTextStyle(TextStyle? style, String styleName, double scale) {
    if (style == null) return null;
    final baseFontSize = style.fontSize ?? _defaultFontSizes[styleName] ?? 14.0;
    return style.copyWith(fontSize: scaleFontSize(baseFontSize, scale: scale));
  }

  /// Creates a scaled TextTheme from a base TextTheme
  /// Applies the font scale factor to all text styles in the theme
  /// Uses Material 3 default font sizes as fallback when theme doesn't specify fontSize
  /// [scale] - The font scale factor to apply (defaults to small screen scale)
  static TextTheme getScaledTextTheme(TextTheme baseTheme, {double? scale}) {
    final effectiveScale = scale ?? smallScreenFontScale;
    return TextTheme(
      displayLarge: _scaleTextStyle(baseTheme.displayLarge, 'displayLarge', effectiveScale),
      displayMedium: _scaleTextStyle(baseTheme.displayMedium, 'displayMedium', effectiveScale),
      displaySmall: _scaleTextStyle(baseTheme.displaySmall, 'displaySmall', effectiveScale),
      headlineLarge: _scaleTextStyle(baseTheme.headlineLarge, 'headlineLarge', effectiveScale),
      headlineMedium: _scaleTextStyle(baseTheme.headlineMedium, 'headlineMedium', effectiveScale),
      headlineSmall: _scaleTextStyle(baseTheme.headlineSmall, 'headlineSmall', effectiveScale),
      titleLarge: _scaleTextStyle(baseTheme.titleLarge, 'titleLarge', effectiveScale),
      titleMedium: _scaleTextStyle(baseTheme.titleMedium, 'titleMedium', effectiveScale),
      titleSmall: _scaleTextStyle(baseTheme.titleSmall, 'titleSmall', effectiveScale),
      bodyLarge: _scaleTextStyle(baseTheme.bodyLarge, 'bodyLarge', effectiveScale),
      bodyMedium: _scaleTextStyle(baseTheme.bodyMedium, 'bodyMedium', effectiveScale),
      bodySmall: _scaleTextStyle(baseTheme.bodySmall, 'bodySmall', effectiveScale),
      labelLarge: _scaleTextStyle(baseTheme.labelLarge, 'labelLarge', effectiveScale),
      labelMedium: _scaleTextStyle(baseTheme.labelMedium, 'labelMedium', effectiveScale),
      labelSmall: _scaleTextStyle(baseTheme.labelSmall, 'labelSmall', effectiveScale),
    );
  }
}

