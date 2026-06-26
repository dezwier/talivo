import 'package:archipelago/src/features/profile/presentation/screens/language_onboarding_screen.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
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
      hasTts: false,
    );

void main() {
  testWidgets('language onboarding shows retry state for catalog failures',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final authProvider = AuthProvider();
    final languagesProvider = LanguagesProvider(
      languageLoader: () async {
        calls++;
        if (calls == 1) {
          throw Exception('offline');
        }
        return [_language('en'), _language('es')];
      },
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider<LanguagesProvider>.value(
            value: languagesProvider,
          ),
          ChangeNotifierProvider<LanguageActivityProvider>(
            create: (_) => LanguageActivityProvider(authProvider),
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

    await tester.pumpAndSettle();

    expect(find.text('Reconnect and try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('What is your native language?'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('What is your native language?'), findsOneWidget);
    expect(find.text('Which language do you want to learn?'), findsOneWidget);
  });
}
