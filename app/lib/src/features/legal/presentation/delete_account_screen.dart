import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:archipelago/src/features/legal/presentation/privacy_policy_screen.dart';

/// Full-screen page for requesting account deletion. Accessible at /delete-account for Play Store "Delete account URL".
class DeleteAccountScreen extends StatelessWidget {
  const DeleteAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Request account deletion'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/'),
          ),
        ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(theme, 'About Talivo', '''
Talivo is a language learning application by Learn from Data. This page explains how you can request that your Talivo account and all associated data be permanently deleted.

For questions or support, contact us at $kPrivacyContactEmail.'''),
            _section(theme, 'How to request account deletion', '''
Follow these steps in the Talivo app to permanently delete your account and all data tied to it:

1. Open the Talivo app (on your phone, tablet, or web browser).
2. Go to the Profile tab.
3. Tap the Settings (gear) button to open Account settings.
4. Scroll to the "Delete account" section.
5. Tap "Delete my account".
6. In the confirmation dialog, type DELETE (in capital letters) and tap the confirm button.

After you confirm, your account and all associated data are permanently deleted. This cannot be undone.'''),
            _section(theme, 'What we delete', '''
When you delete your account, we permanently remove:

• Your account: email address, username, profile information, and sign-in links (e.g. Google or Apple).

• All your learning content: your cards (user progress per lemma), lessons, exercises, and concepts you created—but only those concepts where no other user has added the same card to their deck. Concepts that other users still use are not deleted.

• Your topic subscriptions and any topics you own (when you are the only owner). Notifications and creation logs tied to your account.

• Your profile picture and display name.'''),
            _section(theme, 'What we keep', '''
We do not delete shared resources that other users rely on. For example, if you created a concept or topic that another user has added to their deck or follows, that concept or topic may remain so their learning is not affected. Only your account and data that is exclusively yours are removed.'''),
            _section(theme, 'Retention', '''
After your account is deleted, we may retain certain data as required by law or for legitimate operational purposes (for example, backup retention for a limited period). We do not use deleted account data for any other purpose.'''),
            _section(theme, 'Other option: delete data but keep account', '''
If you only want to remove your content (cards, concepts, topics, profile picture) but keep your account so you can keep using Talivo, use the "Delete all my data (keep account)" option in the same Account settings screen.'''),
            const Divider(height: 32),
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => context.go('/delete-account'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Account deletion',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => context.go('/delete-data'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Data deletion (keep account)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _section(theme, 'Contact', '''
For questions about account deletion or your data, contact us at $kPrivacyContactEmail.'''),
            const SizedBox(height: 32),
          ],
        ),
      ),
    ),
    );
  }

  Widget _section(ThemeData theme, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body.trim(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
