import 'package:archipelago/src/features/profile/presentation/screens/language_onboarding_screen.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Language _language(String code) => Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
    );

User _user({required String native, required String learning}) => User(
      id: 1,
      username: 'user',
      email: 'user@example.com',
      langNative: native,
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

class _TestAuthProvider extends AuthProvider {
  _TestAuthProvider(this.user);

  final User user;

  @override
  User? get currentUser => user;

  @override
  bool get isLoggedIn => false;

  @override
  bool get isLoading => false;
}

class _TestLanguagesProvider extends LanguagesProvider {
  _TestLanguagesProvider(this.enabledLanguages);

  final List<Language> enabledLanguages;

  @override
  List<Language> get languages => enabledLanguages;

  @override
  bool get isInitialized => true;

  @override
  bool get isLoading => false;

  @override
  Future<void> refresh({bool force = false}) async {}
}

void main() {
  testWidgets('preserves enabled saved language during forced reselection',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = _TestAuthProvider(
      _user(native: 'lt', learning: 'de'),
    );
    final languages = _TestLanguagesProvider([
      _language('en'),
      _language('lt'),
      _language('fr'),
    ]);
    addTearDown(auth.dispose);
    addTearDown(languages.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
          ChangeNotifierProvider<LanguageActivityProvider>(
            create: (_) => LanguageActivityProvider(auth),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LanguageOnboardingScreen(),
        ),
      ),
    );
    await tester.pump();

    final dropdowns = tester
        .widgetList<DropdownButtonFormField<Language?>>(
          find.byType(DropdownButtonFormField<Language?>),
        )
        .toList();
    expect(dropdowns, hasLength(2));
    expect(dropdowns.first.initialValue?.code, 'lt');
    expect(dropdowns.last.initialValue, isNull);
  });
}
