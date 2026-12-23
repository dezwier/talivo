import 'package:flutter/material.dart';

/// The colours of the Premium screen: Talivo's gold on dark green, alike in light and dark mode.
class PremiumColors {
  PremiumColors._();

  static const greenLight = Color(0xFF3F6046);
  static const green = Color(0xFF223A2A);
  static const greenDark = Color(0xFF15251B);
  static const free = Color(0xFF5B7A4F);

  static const goldLight = Color(0xFFF3D27C);
  static const gold = Color(0xFFE0B64F);
  static const goldDark = Color(0xFFC8942B);
  static const onGold = Color(0xFF3A2905);

  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [goldLight, goldDark],
  );

  /// Gold for text on the screen's own background.
  static Color goldText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? gold : const Color(0xFF8A6210);

  /// A light wash of gold over a card.
  static Color goldTint(BuildContext context) => Color.alphaBlend(
        gold.withValues(alpha: 0.13),
        Theme.of(context).colorScheme.surface,
      );
}
