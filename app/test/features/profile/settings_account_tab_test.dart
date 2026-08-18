import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/settings_account_tab.dart';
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
  testWidgets('subscription chips rebuild when AuthProvider becomes premium',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(isSubscriber: false));
    final email = TextEditingController();
    final currentPassword = TextEditingController();
    final newPassword = TextEditingController();
    final confirmPassword = TextEditingController();
    addTearDown(() {
      auth.dispose();
      email.dispose();
      currentPassword.dispose();
      newPassword.dispose();
      confirmPassword.dispose();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SettingsAccountTab(
              currentUser: _user(isSubscriber: false),
              scrollController: null,
              emailController: email,
              currentPasswordController: currentPassword,
              newPasswordController: newPassword,
              confirmPasswordController: confirmPassword,
              emailValidator: (_) => null,
              newPasswordValidator: (_) => null,
              confirmPasswordValidator: (_) => null,
              linkedAccountRows: const [],
              isLoadingLinked: false,
              onRequestDeleteAllData: () {},
              onRequestDeleteAccount: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);

    auth.debugSetCurrentUserForTest(_user(isSubscriber: true));
    await tester.pump();

    expect(find.text('Free'), findsNothing);
    expect(find.text('Premium'), findsOneWidget);
  });
}
