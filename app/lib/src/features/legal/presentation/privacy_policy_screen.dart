import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Placeholder contact email for privacy requests. Replace with your actual address.
const String kPrivacyContactEmail = 'privacy@example.com';

/// Last updated date shown in the policy. Update when you change the policy text.
const String kPrivacyPolicyLastUpdated = 'February 20, 2025';

/// Full-screen privacy policy page. Accessible at /privacy on web for Google and users.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(theme, 'Introduction', '''
Talivo ("we", "our", or "the app") is a language learning application that uses your own photos and phrases to create flashcards and supports spaced repetition (Leitner system). This Privacy Policy applies to the Talivo app and its web version and describes how we collect, use, and protect your information. By using Talivo, you agree to this policy.'''),
            _section(theme, 'Data we collect', '''
• Account data: When you register or sign in (including via Google or Apple), we collect and store your email address, username, and optionally your name and profile photo. Passwords are stored in hashed form on our servers.

• Learning content: Flashcards you create, including images, captions, translations, topics, and descriptions, are stored to provide the service and sync across your devices.

• Progress and settings: Your learning progress (e.g. Leitner bin state), daily goals, language preferences, and app settings (e.g. theme, notification preferences) are stored to personalize your experience.

• Device and local storage: The app stores an authentication token and preferences (e.g. dark mode) on your device or in your browser (e.g. via localStorage on web) to keep you signed in and remember your choices.'''),
            _section(theme, 'How we use your data', '''
We use your data to provide and improve the Talivo service: to operate your account, sync your flashcards and progress, run learning exercises, and support you. We do not use your data for third-party advertising or sell your personal information.'''),
            _section(theme, 'Legal basis', '''
Where applicable (e.g. in the European Union), we process your data on the basis of performing our contract with you (providing the app) and, where relevant, your consent. You may withdraw consent or request restriction of processing by contacting us (see Contact).'''),
            _section(theme, 'Sharing', '''
• Sign-in providers: If you sign in with Google or Apple, their respective privacy policies apply to the data they process. We receive only the information necessary to create or link your account (e.g. email, name).

• Backend and API: Your account and learning data are sent to our servers to provide the service. We do not sell or share your personal data with third parties for their marketing purposes.'''),
            _section(theme, 'Retention', '''
We retain your account and learning data until you delete your account or request deletion. After account deletion, we may retain certain data as required by law or for legitimate operational purposes (e.g. backup retention for a limited period).'''),
            _section(theme, 'Your rights', '''
Depending on your location, you may have the right to access, correct, delete, or export your personal data, or to object to or restrict certain processing. To exercise these rights or ask questions about your data, please contact us at $kPrivacyContactEmail. We will respond in accordance with applicable law.'''),
            _section(theme, 'Children', '''
Talivo is not directed at children under 13 (or under 16 in the EU). We do not knowingly collect personal information from children. If you believe we have collected data from a child, please contact us and we will delete it.'''),
            _section(theme, 'Changes to this policy', '''
We may update this Privacy Policy from time to time. The "Last updated" date at the bottom will be revised when we make changes. Continued use of Talivo after changes constitutes acceptance of the updated policy. We encourage you to review this page periodically.'''),
            _section(theme, 'Contact', '''
For privacy-related requests, questions, or complaints, contact us at $kPrivacyContactEmail.'''),
            const SizedBox(height: 24),
            Text(
              'Last updated: $kPrivacyPolicyLastUpdated',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 32),
          ],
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
