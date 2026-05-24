import 'package:flutter/material.dart';

import 'package:archipelago/src/features/legal/presentation/legal_markdown_screen.dart';

const String kPrivacyPolicyAsset = 'assets/policies/privacy-policy.md';

/// Full-screen privacy policy page. Accessible at /privacy on web for Google and users.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalMarkdownScreen(
      title: 'Privacy Policy',
      assetPath: kPrivacyPolicyAsset,
    );
  }
}
