import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/account_strings_l10n.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_subscription_header.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

User _user({required bool isSubscriber}) {
  return User(
    id: 50,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    createdAt: '2026-01-01T00:00:00Z',
    isSubscriber: isSubscriber,
  );
}

void main() {
  testWidgets('subscription chips rebuild when AuthProvider becomes premium', (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(isSubscriber: false));
    addTearDown(auth.dispose);
    bool? openedWithCta;

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SettingsSubscriptionHeader(
              currentUser: _user(isSubscriber: false),
              onOpenPremiumDrawer: ({bool showCta = true}) => openedWithCta = showCta,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
    await tester.tap(find.text('Premium'));
    expect(openedWithCta, isTrue);

    auth.debugSetCurrentUserForTest(_user(isSubscriber: true));
    await tester.pump();

    expect(find.text('Free'), findsNothing);
    expect(find.text('Premium'), findsOneWidget);
    await tester.tap(find.text('Premium'));
    expect(openedWithCta, isFalse);
  });

  test('account strings keep the placeholders the shared tabs fill in, in every language', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final strings = (await AppLocalizations.delegate.load(locale)).accountStrings;
      final where = 'in ${locale.languageCode}';
      expect(strings.emailSent, contains('{email}'), reason: where);
      expect(strings.linkedNotice, contains('{method}'), reason: where);
      expect(strings.unlinkedNotice, contains('{method}'), reason: where);
      expect(strings.unlinkBody, contains('{method}'), reason: where);
      expect(strings.typeToConfirm, contains('{phrase}'), reason: where);
      expect(strings.deleteDataPhrase, isNotEmpty, reason: where);
      expect(strings.deleteAccountPhrase, isNotEmpty, reason: where);
    }
  });
}
