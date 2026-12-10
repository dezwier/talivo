import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:mocktail/mocktail.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_strings_l10n.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _Auth extends Mock implements fb.FirebaseAuth {}

class _Flows extends Mock implements ProviderFlows {}

class _Backend extends Mock implements AccountBackend {}

void main() {
  setUpAll(() => registerFallbackValue(SignInMethod.google));

  testWidgets(
      'the shared sign-in screen in Talivo\'s words, Apple\'s own button, Google under it',
      (tester) async {
    final firebase = _Auth();
    final flows = _Flows();
    when(() => firebase.userChanges()).thenAnswer((_) => const Stream.empty());
    when(() => flows.isAvailable(any())).thenAnswer((_) async => true);
    final account = AccountController(
      backend: _Backend(),
      methods: {SignInMethod.password, SignInMethod.google, SignInMethod.apple},
      auth: firebase,
      flows: flows,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: SignInView(
              account: account,
              strings: AppLocalizations.of(context)!.signInStrings,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Tab), findsNWidgets(2));
    expect(find.text('Sign In'),
        findsAtLeastNWidgets(2)); // the tab and the button
    expect(find.text("Don't have an account? Sign up!"), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Sign in with Apple'), findsOneWidget);
  });
}
