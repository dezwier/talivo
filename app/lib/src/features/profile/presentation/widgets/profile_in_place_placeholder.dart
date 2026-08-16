import 'package:flutter/material.dart';

/// Muted block that reserves layout for content that has not loaded yet.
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
    final color =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: shape,
          borderRadius: shape == BoxShape.circle
              ? null
              : (borderRadius ?? BorderRadius.circular(height / 3)),
        ),
      ),
    );
  }
}
