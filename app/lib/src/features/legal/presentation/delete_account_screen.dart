import 'package:flutter/material.dart';

import 'package:archipelago/src/features/legal/presentation/legal_markdown_screen.dart';

/// Full-screen page for requesting account deletion. Accessible at /delete-account for Play Store "Delete account URL".
class DeleteAccountScreen extends StatelessWidget {
  const DeleteAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalMarkdownScreen(
      title: 'Request account deletion',
      assetPath: 'assets/policies/delete-account.md',
      showDeletionLinks: true,
    );
  }
}
