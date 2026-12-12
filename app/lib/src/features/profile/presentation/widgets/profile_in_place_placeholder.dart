import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';

/// Pulsing block that reserves layout for content that has not loaded yet.
class ProfileInPlacePlaceholder extends StatelessWidget {
  final double? width;
  final double height;
  final BorderRadius? borderRadius;
  final BoxShape shape;

  const ProfileInPlacePlaceholder({
    super.key,
    this.width,
    this.height = 12,
    this.borderRadius,
    this.shape = BoxShape.rectangle,
  });

  const ProfileInPlacePlaceholder.circle({
    super.key,
    required double size,
  })  : width = size,
        height = size,
        borderRadius = null,
        shape = BoxShape.circle;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final radius = shape == BoxShape.circle
        ? BorderRadius.circular(height / 2)
        : (borderRadius ?? BorderRadius.circular(height / 3));
    return SizedBox(
      width: width,
      height: height,
      child: PulsePlaceholder(
        color: onSurface.withValues(alpha: 0.06),
        highlight: onSurface.withValues(alpha: 0.12),
        borderRadius: radius,
      ),
    );
  }
}
