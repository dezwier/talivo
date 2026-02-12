import 'package:flutter/material.dart';

/// Displays an app logo asset trimmed by 20% on all sides (shows center 60%)
/// so the logo appears bigger in the same space.
class AppLogo extends StatelessWidget {
  final String assetPath;
  final double width;
  final double height;

  const AppLogo({
    super.key,
    required this.assetPath,
    this.width = 40,
    this.height = 32,
  });

  @override
  Widget build(BuildContext context) {
    // Trim 20% from all sides -> show center 60%; scale image up then clip
    const visibleFraction = 0.5;
    final innerWidth = width / visibleFraction;
    final innerHeight = height / visibleFraction;
    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: Center(
          child: SizedBox(
            width: innerWidth,
            height: innerHeight,
            child: Image.asset(
              assetPath,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
