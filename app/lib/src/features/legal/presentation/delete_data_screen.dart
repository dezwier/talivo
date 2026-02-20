import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/common_widgets/info_drawer.dart';
import 'package:archipelago/src/constants/app_typography.dart';

import 'privacy_policy_screen.dart';

/// Full-screen page for requesting data deletion (keep account). Accessible at /delete-data for Play Store "Delete data URL".
class DeleteDataScreen extends StatefulWidget {
  const DeleteDataScreen({super.key});

  @override
  State<DeleteDataScreen> createState() => _DeleteDataScreenState();
}

class _DeleteDataScreenState extends State<DeleteDataScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const topBarTextColor = Colors.white;
    return Scaffold(
      key: _scaffoldKey,
      drawer: const InfoDrawer(),
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(
              assetPath: 'assets/images/app_logo_transparant.png',
              width: 45,
              height: 45,
            ),
            const SizedBox(width: 12),
            Text(
              'Request data deletion',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: AppTypography.scaleFontSize(24),
                color: topBarTextColor,
              ),
            ),
          ],
        ),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: topBarTextColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          tooltip: 'Back',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            tooltip: 'Menu',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(theme, 'About Talivo', '''
Talivo is a language learning application by Learn from Data. This page explains how you can request that all your data in Talivo be deleted while keeping your account, so you can continue using the app with an empty profile.

For questions or support, contact us at $kPrivacyContactEmail.'''),
            _section(theme, 'How to request data deletion', '''
Follow these steps in the Talivo app to delete all your content but keep your account:

1. Open the Talivo app (on your phone, tablet, or web browser).
2. Go to the Profile tab.
3. Tap the Settings (gear) button to open Account settings.
4. Scroll to the "Delete all data" section.
5. Tap "Delete all my data (keep account)".
6. In the confirmation dialog, type DELETE DATA (in capital letters) and tap the confirm button.

After you confirm, all your content is permanently removed. Your account (email, username, sign-in) remains so you can log in again and use Talivo with a clean slate. This cannot be undone.'''),
            _section(theme, 'What we delete', '''
When you request data deletion (keep account), we permanently remove:

• All your learning content: your cards (user progress per lemma), lessons, and exercises.

• All concepts you created, including their images and any cards other users had from those concepts (because the concept is removed).

• All topics you are the only owner of. Your subscriptions to other topics are removed.

• Notifications and creation logs tied to your account.

• Your profile picture and display name.

Your account (email, username, password or sign-in links) is kept so you can continue to use Talivo.'''),
            _section(theme, 'What we keep', '''
We keep your account so you can sign in again: email address, username, and sign-in method (e.g. Google or Apple). After data deletion, your profile will have no picture and no display name; you can add new content and continue learning.'''),
            _section(theme, 'Retention', '''
After your data is deleted, we may retain certain data as required by law or for legitimate operational purposes (for example, backup retention for a limited period). We do not use deleted data for any other purpose.'''),
            _section(theme, 'Other option: delete your full account', '''
If you want to delete your account entirely (so you can no longer log in and all data tied to you is removed), use the "Delete my account" option in the same Account settings screen.'''),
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
For questions about data deletion or your account, contact us at $kPrivacyContactEmail.'''),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  static Widget _section(ThemeData theme, String title, String body) {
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
