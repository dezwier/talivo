import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/floating_round_button.dart';

/// Compact outlined header chip: stadium shape, 1px grey border, no shadow.
///
/// Used for top-row actions (Tips, Filters, Manage, Catalog, dismiss, back).
class HeaderChipButton extends StatelessWidget {
  static const double iconSize = 16;
  static const double borderWidth = 1;
  static const double defaultSize = 30;

  final IconData icon;
  final VoidCallback? onPressed;
  final String? label;
  final String? tooltip;
  final Color? iconColor;
  final bool muted;

  /// When set, draws a square (circular) control of this size. Typical for
  /// icon-only dismiss/back actions.
  final double? size;

  /// A small dot at its top right: something is on behind it (a filter narrows the cards).
  final bool badge;

  const HeaderChipButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.label,
    this.tooltip,
    this.iconColor,
    this.muted = false,
    this.size,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasLabel = label != null && label!.isNotEmpty;
    final enabled = onPressed != null && !muted;
    final foreground = colorScheme.onSurface.withValues(
      alpha: muted ? 0.24 : 0.78,
    );
    final borderColor = colorScheme.outline.withValues(
      alpha: muted ? 0.14 : 0.28,
    );
    final resolvedIconSize = size == null
        ? iconSize
        : (size! * iconSize / defaultSize).clamp(iconSize, 24.0);

    final chip = Material(
      color: colorScheme.surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        customBorder: const StadiumBorder(),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          padding: size != null
              ? EdgeInsets.zero
              : (hasLabel
                  ? const EdgeInsets.fromLTRB(10, 6, 12, 6)
                  : const EdgeInsets.all(6)),
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: borderWidth),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: resolvedIconSize,
                color: iconColor ?? foreground,
              ),
              if (hasLabel) ...[
                const SizedBox(width: 6),
                Text(
                  label!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final tooltipMessage = tooltip ?? label;
    Widget result = chip;
    if (tooltipMessage != null && tooltipMessage.isNotEmpty) {
      result = Tooltip(message: tooltipMessage, child: result);
    }
    if (badge) {
      result = Stack(
        clipBehavior: Clip.none,
        children: [
          result,
          const Positioned(top: -1, right: -1, child: IgnorePointer(child: FilterDot(size: 9))),
        ],
      );
    }
    // Shrink-wrap in both axes so tight parent constraints (Scaffold body,
    // overlay positioning via GlobalKey) do not stretch the chip.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [result],
        ),
      ],
    );
  }
}
