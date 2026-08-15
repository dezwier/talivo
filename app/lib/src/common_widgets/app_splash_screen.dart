import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';

/// Full-screen splash shown on cold start until the initial page is ready.
/// Background uses the current theme (light/dark); centered transparent logo works on both.
class AppSplashScreen extends StatelessWidget {
  const AppSplashScreen({super.key});

  static const String _logoPath = 'assets/images/app_logo_transparant.png';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backgroundColor = theme.scaffoldBackgroundColor;

    return ColoredBox(
      color: backgroundColor,
      child: const Center(
        child: AppLogo(
          assetPath: _logoPath,
          width: 240,
          height: 120,
        ),
      ),
    );
  }
}
