import 'package:flutter/material.dart';

/// Chat-only greens, aligned with Talivo lesson / success tones.
abstract final class ChatStyle {
  static const green = Color(0xFF6B8E5A);
  static const greenSoft = Color(0xFF97B68A);
  static const greenDeep = Color(0xFF4D7D50);
  static const onGreen = Color(0xFFFFFFFF);
  static const onGreenSoft = Color(0xFF243326);

  /// Green for text and outlines drawn straight onto a card.
  ///
  /// [greenDeep] is tuned for light cards; on a dark one it falls to roughly
  /// 2.5:1, so dark mode reads off the softer green instead.
  static Color accentOn(Brightness brightness) =>
      brightness == Brightness.dark ? greenSoft : greenDeep;
}
