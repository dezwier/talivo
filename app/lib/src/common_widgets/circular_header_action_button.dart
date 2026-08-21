import 'package:flutter/material.dart';

/// Compact circular header control used by lesson and create screens.
class CircularHeaderActionButton extends StatelessWidget {
  static const double size = 30;
  static const double iconSize = 18;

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
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = colorScheme.onSurface.withValues(
      alpha: muted ? 0.24 : 0.78,
    );

    return Tooltip(
      message: tooltip,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.surfaceContainerHigh,
          foregroundColor: foreground,
          disabledBackgroundColor:
              colorScheme.surfaceContainerHigh.withValues(alpha: 0.55),
          disabledForegroundColor: foreground,
          elevation: 0,
          visualDensity: VisualDensity.standard,
          padding: EdgeInsets.zero,
          minimumSize: const Size(size, size),
          maximumSize: const Size(size, size),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size / 2),
          ),
        ),
        child: Icon(icon, size: iconSize),
      ),
    );
  }
}
