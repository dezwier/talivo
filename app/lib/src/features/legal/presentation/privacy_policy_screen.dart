import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Contact email for privacy requests. Set to your real address (e.g. privacy@yourdomain.com).
const String kPrivacyContactEmail = 'info@learnfromdata.ai';

/// Date shown as "Last updated" in the policy. Change this whenever you edit the policy text.
const String kPrivacyPolicyLastUpdated = 'February 20, 2025';

/// Full-screen privacy policy page. Accessible at /privacy on web for Google and users.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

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
          title: const Text('Privacy Policy'),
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
            _section(theme, 'Introduction', '''
Talivo ("we", "our", or "the app") is a language learning application that uses your own photos and phrases to create flashcards and supports spaced repetition (Leitner system). This Privacy Policy applies to the Talivo app and its web version and describes how we collect, use, and protect your information. By using Talivo, you agree to this policy.

The data controller responsible for your personal data is Learn from Data. You can reach us at $kPrivacyContactEmail; for a postal address if required by your jurisdiction, please contact us.'''),
            _section(theme, 'Data we collect', '''
• Account data: When you register or sign in (including via Google or Apple), we collect and store your email address, username, and optionally your name and profile photo. Passwords are stored in hashed form on our servers.

• Learning content: Flashcards you create, including images, captions, translations, topics, and descriptions, are stored to provide the service and sync across your devices.

• Photos and camera: If you grant access, we use your device camera and photo library only to let you create flashcards (e.g. selecting or taking photos for cards). We do not use your photos or camera for advertising, analytics, or any purpose other than providing this functionality.

• Progress and settings: Your learning progress (e.g. Leitner bin state), daily goals, language preferences, and app settings (e.g. theme, notification preferences) are stored to personalize your experience.

• Device and local storage: The app stores an authentication token and preferences (e.g. dark mode) on your device or in your browser (e.g. via localStorage on web) to keep you signed in and remember your choices.'''),
            _section(theme, 'How we use your data', '''
We use your data to provide and improve the Talivo service: to operate your account, sync your flashcards and progress, run learning exercises, and support you. We do not use your data for third-party advertising or sell your personal information.'''),
            _section(theme, 'Legal basis', '''
Where applicable (e.g. in the European Union), we process your data on the basis of performing our contract with you (providing the app) and, where relevant, your consent. You may withdraw consent or request restriction of processing by contacting us (see Contact).'''),
            _section(theme, 'Sharing', '''
• Sign-in providers: If you sign in with Google or Apple, their respective privacy policies apply to the data they process. We receive only the information necessary to create or link your account (e.g. email, name).

• Backend and API: Your account and learning data are sent to our servers to provide the service. We do not sell or share your personal data with third parties for their marketing purposes. We do not use third-party analytics or advertising SDKs that collect personal data.'''),
            _section(theme, 'Security', '''
We protect your data using industry-standard measures: data is transmitted over HTTPS (TLS); passwords are stored in hashed form; and we use secure storage and access controls on our systems. No method of transmission or storage is 100% secure; we encourage you to use a strong password and keep your account credentials private.'''),
            _section(theme, 'Data location and international transfer', '''
Your data may be stored and processed on servers located in one or more countries (including outside your country of residence) to operate the service. Where we transfer data internationally, we rely on appropriate safeguards (such as adequacy decisions or standard contractual clauses) as required by applicable law.'''),
            _section(theme, 'Retention', '''
We retain your account and learning data until you delete your account or request deletion. After account deletion, we may retain certain data as required by law or for legitimate operational purposes (e.g. backup retention for a limited period).'''),
            _section(theme, 'Your rights', '''
Depending on your location, you may have the right to access, correct, delete, or export your personal data, or to object to or restrict certain processing. To exercise these rights or ask questions about your data, please contact us at $kPrivacyContactEmail. We will respond in accordance with applicable law.

California residents: We do not sell your personal information. Under the California Consumer Privacy Act (CCPA) you may have the right to know what personal information we collect, to delete it, to correct it, and to opt out of "sale" or "sharing" (we do not sell or share for cross-context behavioral advertising). To exercise these rights, contact us at $kPrivacyContactEmail.'''),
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
