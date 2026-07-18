import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/user_language_availability.dart';
import 'package:flutter_test/flutter_test.dart';

Language _language(String code) => Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
      hasTts: false,
    );

User _user({String native = 'en', String? learning}) => User(
      id: 1,
      username: 'u',
      email: 'u@example.com',
      langNative: native,
      langLearning: learning,
      createdAt: '2020-01-01T00:00:00Z',
    );

void main() {
  test('userLanguagesAreEnabled accepts enabled native and learning codes', () {
    final enabled = [_language('en'), _language('fr')];
    expect(
      userLanguagesAreEnabled(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: enabled,
      ),
      isTrue,
    );
  });

  test('userLanguagesAreEnabled rejects disabled learning code', () {
    final enabled = [_language('en')];
    expect(
      userLanguagesAreEnabled(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: enabled,
      ),
      isFalse,
    );
  });

  test('userLanguagesAreEnabled rejects disabled native code', () {
    final enabled = [_language('fr')];
    expect(
      userLanguagesAreEnabled(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: enabled,
      ),
      isFalse,
    );
  });

  test('userLanguagesAreEnabled fails open when catalog is empty', () {
    expect(
      userLanguagesAreEnabled(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: const [],
      ),
      isTrue,
    );
  });

  test('language setup gate defers a disabled language during active lesson',
      () {
    expect(
      shouldGateUserForLanguageSetup(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: [_language('en'), _language('de')],
        catalogInitialized: true,
        isLessonActive: true,
      ),
      isFalse,
    );
  });

  test('language setup gate activates after lesson ends', () {
    expect(
      shouldGateUserForLanguageSetup(
        user: _user(native: 'en', learning: 'fr'),
        enabledLanguages: [_language('en'), _language('de')],
        catalogInitialized: true,
        isLessonActive: false,
      ),
      isTrue,
    );
  });

  test('incomplete initial language setup is never deferred', () {
    expect(
      shouldGateUserForLanguageSetup(
        user: _user(learning: null),
        enabledLanguages: [_language('en'), _language('fr')],
        catalogInitialized: true,
        isLessonActive: true,
      ),
      isTrue,
    );
  });
}
