import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/app_language_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

const _ui = ['en', 'en_US', 'nl', 'nl_NL', 'lt', 'de', 'es', 'it', 'pt', 'pt_PT', 'fr'];

User _user(String native, [String? learning]) => User(
      id: 1,
      username: 'u',
      email: 'u@example.com',
      langNative: native,
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

String _pick(String native, String? learning, {bool useLearning = false}) =>
    AppLanguageProvider.pick(
        native: native, learning: learning, useLearning: useLearning, uiLanguages: _ui);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the native language when the app has it, its regional variant too', () {
    expect(_pick('nl', 'es'), 'nl');
    expect(_pick('nd', 'es'), 'nl_NL');
    expect(_pick('us', 'es'), 'en_US');
    expect(_pick('br', 'es'), 'pt');
    expect(_pick('pt', 'es'), 'pt_PT');
    expect(_pick('xl', 'fr'), 'es');
  });

  test('English when the app has no translation of the native language', () {
    expect(_pick('jp', 'nl'), 'en');
    expect(_pick('tr', null), 'en');
  });

  test('the learning language when switched to it and the app has it', () {
    expect(_pick('jp', 'fr', useLearning: true), 'fr');
    expect(_pick('nl', 'us', useLearning: true), 'en_US');
    // The app has no Arabic: the native language still.
    expect(_pick('nl', 'ar', useLearning: true), 'nl');
    expect(_pick('jp', 'ar', useLearning: true), 'en');
  });

  test('follows the signed-in user and the switch, kept on the device', () async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user('de', 'it'));
    final settings = AppSettings.fixed(languages: _ui, language: 'en');
    final provider = await AppLanguageProvider.load(auth, settings);
    expect(settings.language, 'de');
    expect(provider.canUseLearningLanguage('it'), isTrue);
    expect(provider.canUseLearningLanguage('ar'), isFalse);

    await provider.setUseLearningLanguage(true);
    expect(settings.language, 'it');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(AppLanguageProvider.useLearningKey), isTrue);

    auth.debugSetCurrentUserForTest(_user('de', 'jp'));
    expect(settings.language, 'de');

    // Signed out: the language stays.
    auth.debugSetCurrentUserForTest(null);
    expect(settings.language, 'de');

    final again = await AppLanguageProvider.load(
        AuthProvider()..debugSetCurrentUserForTest(_user('de', 'fr')), settings);
    expect(again.useLearningLanguage, isTrue);
    expect(settings.language, 'fr');
  });
}
