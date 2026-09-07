import 'package:flutter/material.dart';

/// Pastel background per CEFR level. Greens for A, blues for B, ambers for C.
///
/// Shared by the grammar catalog, the profile tracks, and the hub headers so
/// one level always reads as the same colour across the app.
Color cefrPastelBg(String cefr, ColorScheme colorScheme) {
  final normalized = cefr.trim().toUpperCase();
  final isDarkTheme = colorScheme.brightness == Brightness.dark;
  switch (normalized) {
    case 'A1':
      return isDarkTheme ? const Color(0xFF81C784) : const Color(0xFFC8E6C9);
    case 'A2':
      return isDarkTheme ? const Color(0xFF66BB6A) : const Color(0xFFA5D6A7);
    case 'B1':
      return isDarkTheme ? const Color(0xFF64B5F6) : const Color(0xFFBBDEFB);
    case 'B2':
      return isDarkTheme ? const Color(0xFF42A5F5) : const Color(0xFF90CAF9);
    case 'C1':
      return isDarkTheme ? const Color(0xFFFFD54F) : const Color(0xFFFFECB3);
    case 'C2':
      return isDarkTheme ? const Color(0xFFFFCA28) : const Color(0xFFFFE082);
    default:
      return colorScheme.surfaceContainerHighest;
  }
}

/// Readable foreground for a [cefrPastelBg] background.
///
/// The pastels stay light in dark mode, so the ink is picked from the
/// background's own luminance rather than from `colorScheme.onSurface`, which
/// would put near-white text on a light green badge.
Color onCefrPastelBg(Color bg, ColorScheme colorScheme) {
  return bg.computeLuminance() < 0.4 ? Colors.white : const Color(0xFF1C1B1F);
}

/// Numeric skill levels use the same pastel pairs as CEFR: two greens, two
/// blues, two golds.
///
/// 1–10 A1, 11–20 A2, 21–30 B1, 31–40 B2, 41–50 C1, 51–99 C2.
Color skillLevelPastelBg(int level, ColorScheme colorScheme) {
  if (level <= 10) return cefrPastelBg('A1', colorScheme);
  if (level <= 20) return cefrPastelBg('A2', colorScheme);
  if (level <= 30) return cefrPastelBg('B1', colorScheme);
  if (level <= 40) return cefrPastelBg('B2', colorScheme);
  if (level <= 50) return cefrPastelBg('C1', colorScheme);
  return cefrPastelBg('C2', colorScheme);
}
