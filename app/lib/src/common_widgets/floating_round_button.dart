import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/apple_glass.dart';

/// A round button floating over a screen's content, above the home's tab bar. Where Apple draws
/// the bar in Liquid Glass (iOS 26) it is Apple's glass button, so the two look as one; elsewhere
/// a circle in the surface colour with a hairline edge and a soft shadow, as Material floats it.
/// The same size and place on both, so the screen reads the same.
///
/// [prominent] marks the screen's main action: the same size, in the primary colour.
class FloatingRoundButton extends StatelessWidget {
  const FloatingRoundButton({
    super.key,
    required this.symbol,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.prominent = false,
    this.busy = false,
    this.badge = false,
  });

  /// Across, in logical pixels.
  static const double size = 46;

  /// The SF Symbol on Apple's glass.
  final String symbol;

  /// The Material icon elsewhere.
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool prominent;

  /// Working: a spinner where the app draws the button, disabled on Apple's.
  final bool busy;

  /// A small dot at its top right: something is on behind it (a filter narrows the cards).
  final bool badge;

  static const badgeKey = ValueKey<String>('floating-round-button-badge');

  @override
  Widget build(BuildContext context) {
    const across = size;
    final button = AppleGlass.isUsed ? _glass(context, across) : _drawn(context, across);
    return SizedBox.square(
      dimension: across,
      child: badge
          ? Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                button,
                const Positioned(top: 1, right: 1, child: IgnorePointer(child: FilterDot(key: badgeKey))),
              ],
            )
          : button,
    );
  }

  Widget _glass(BuildContext context, double across) {
    final scheme = Theme.of(context).colorScheme;
    return CNButton.icon(
      icon: CNSymbol(symbol, size: 18),
      onPressed: onPressed,
      enabled: onPressed != null && !busy,
      tint: prominent ? scheme.primary : null,
      semanticLabel: tooltip,
      config: CNButtonConfig(
        style: prominent ? CNButtonStyle.prominentGlass : CNButtonStyle.glass,
        width: across,
        minHeight: across,
      ),
    );
  }

  Widget _drawn(BuildContext context, double across) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = prominent ? scheme.onPrimary : scheme.onSurface;
    final button = Material(
      color: prominent ? scheme.primary : scheme.surface,
      shape: CircleBorder(
        side: prominent
            ? BorderSide.none
            : BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
                width: 0.5),
      ),
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onPressed,
        child: Center(
          child: busy
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: foreground),
                )
              : Icon(icon, size: 22, color: foreground),
        ),
      ),
    );
    final message = tooltip;
    return message == null || message.isEmpty
        ? button
        : Tooltip(message: message, child: button);
  }
}

/// The small dot on a filter button while a filter narrows the cards.
class FilterDot extends StatelessWidget {
  const FilterDot({super.key, this.size = 10});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.surface, width: 1.5),
      ),
    );
  }
}
