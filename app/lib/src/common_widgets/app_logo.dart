import 'package:flutter/material.dart';

/// Displays an app logo asset with [BoxFit.contain].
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
    return SizedBox(
      width: width,
      height: height,
      child: Image.asset(
        assetPath,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
