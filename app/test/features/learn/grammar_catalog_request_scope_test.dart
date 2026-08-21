import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_request_scope.dart';

void main() {
  test('tryParse requires both language codes', () {
    expect(
      GrammarCatalogRequestScope.tryParse(
        userId: 1,
        learningLanguageCode: 'es',
        nativeLanguageCode: null,
      ),
      isNull,
    );
    expect(
      GrammarCatalogRequestScope.tryParse(
        userId: 1,
        learningLanguageCode: '  ',
        nativeLanguageCode: 'en',
      ),
      isNull,
    );
  });

  test('same pair different users do not match and use distinct cache keys',
      () {
    final userA = GrammarCatalogRequestScope.tryParse(
      userId: 1,
      learningLanguageCode: 'ES',
      nativeLanguageCode: 'EN',
    )!;
    final userB = GrammarCatalogRequestScope.tryParse(
      userId: 2,
      learningLanguageCode: 'es',
      nativeLanguageCode: 'en',
    )!;
    expect(userA.pairKey, userB.pairKey);
    expect(userA.matches(userB), isFalse);
    expect(userA.cacheKey, isNot(userB.cacheKey));
  });

  test('stale language pair is rejected after a learning-language switch', () {
    final inFlight = GrammarCatalogRequestScope.tryParse(
      userId: 7,
      learningLanguageCode: 'es',
      nativeLanguageCode: 'en',
    )!;
    final current = GrammarCatalogRequestScope.tryParse(
      userId: 7,
      learningLanguageCode: 'fr',
      nativeLanguageCode: 'en',
    )!;
    expect(inFlight.matches(current), isFalse);
    expect(inFlight.cacheKey.contains('es'), isTrue);
    expect(current.cacheKey.contains('fr'), isTrue);
  });

  test('anonymous and signed-in fetches for the same pair stay isolated', () {
    final signedIn = GrammarCatalogRequestScope.tryParse(
      userId: 3,
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
    )!;
    final anonymous = GrammarCatalogRequestScope.tryParse(
      userId: null,
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
    )!;
    expect(signedIn.matches(anonymous), isFalse);
    expect(signedIn.cacheKey, isNot(anonymous.cacheKey));
  });
}
