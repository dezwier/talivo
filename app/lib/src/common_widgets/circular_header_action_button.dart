import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';

/// Compact circular header control used by lesson and create screens.
class CircularHeaderActionButton extends StatelessWidget {
  static const double size = HeaderChipButton.defaultSize;
  static const double iconSize = HeaderChipButton.iconSize;

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool muted;

  const CircularHeaderActionButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return HeaderChipButton(
      icon: icon,
      onPressed: onPressed,
      tooltip: tooltip,
      muted: muted,
      size: size,
    );
  }
}
