import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_sheet.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/app_language_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _Auth extends Mock implements fb.FirebaseAuth {}

class _FirebaseUser extends Mock implements fb.User {}

class _Info extends Mock implements fb.UserInfo {}

class _Flows extends Mock implements ProviderFlows {}

class _Backend extends Mock implements AccountBackend {}

final _user = User(
  id: 50,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  createdAt: '2026-01-01T00:00:00Z',
);

void main() {
  setUpAll(() => registerFallbackValue(SignInMethod.google));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _Backend backend;
  late AccountController account;
  late AuthProvider auth;

  setUp(() {
    final firebase = _Auth();
    final firebaseUser = _FirebaseUser();
    final flows = _Flows();
    backend = _Backend();
    final password = _Info();
    when(() => password.providerId).thenReturn(SignInMethod.password.providerId);
    when(() => firebase.userChanges()).thenAnswer((_) => const Stream.empty());
    when(() => firebase.currentUser).thenReturn(firebaseUser);
    when(() => firebaseUser.email).thenReturn('tester@example.com');
    when(() => firebaseUser.providerData).thenReturn([password]);
    when(() => flows.isAvailable(any())).thenAnswer((_) async => true);
    when(() => backend.deleteData()).thenAnswer((_) async {});
    account = AccountController(
      backend: backend,
      methods: {SignInMethod.password, SignInMethod.google},
      auth: firebase,
      flows: flows,
    );
    auth = AuthProvider()..debugSetCurrentUserForTest(_user);
  });

  Future<void> pumpSheet(WidgetTester tester, {VoidCallback? onDataDeleted}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings.fixed(languages: const ['en', 'nl']);
    final appLanguage = await AppLanguageProvider.load(auth, settings);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<AccountController>.value(value: account),
          ChangeNotifierProvider<AppSettings>.value(value: settings),
          ChangeNotifierProvider<AppLanguageProvider>.value(value: appLanguage),
          ChangeNotifierProvider<LanguagesProvider>(create: (_) => LanguagesProvider()),
          ChangeNotifierProvider<LanguageActivityProvider>(create: (_) => LanguageActivityProvider(auth)),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsSheet(currentUser: _user, onDataDeleted: onDataDeleted)),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(Tab, label));
    await tester.pumpAndSettle();
  }

  testWidgets('Save shows on the Profile tab only; the Account tab has its own buttons', (tester) async {
    await pumpSheet(tester);
    expect(find.text('Save'), findsNothing);

    await openTab(tester, 'Profile');
    expect(find.text('Save'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'tester'), findsOneWidget);

    await openTab(tester, 'Account');
    expect(find.text('Save'), findsNothing);
    expect(find.text('Subscription Status'), findsOneWidget);
    expect(find.text('Change email'), findsOneWidget);
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Danger zone'), findsOneWidget);
  });

  testWidgets('Delete data asks for the phrase, deletes, and tells the app', (tester) async {
    var dataDeleted = 0;
    await pumpSheet(tester, onDataDeleted: () => dataDeleted++);
    await openTab(tester, 'Account');

    await tester.tap(find.text('Delete data'));
    await tester.pumpAndSettle();
    expect(find.text('Type DELETE DATA to confirm.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'DELETE DATA');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(() => backend.deleteData()).called(1);
    expect(dataDeleted, 1);
    // The snackbar's timer.
    await tester.pump(const Duration(seconds: 5));
  });
}
