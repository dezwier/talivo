import 'package:flutter/material.dart';

import 'package:archipelago/src/features/legal/presentation/legal_markdown_screen.dart';

/// Full-screen page for requesting data deletion (keep account). Accessible at /delete-data for Play Store "Delete data URL".
class DeleteDataScreen extends StatelessWidget {
  const DeleteDataScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LegalMarkdownScreen(
      title: 'Request data deletion',
      assetPath: 'assets/policies/delete-data.md',
      showDeletionLinks: true,
    );
  }
}
