import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:flutter_test/flutter_test.dart';

Language _language(String code) => Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
      hasTts: false,
    );

void main() {
  group('LanguagesProvider', () {
    test('surfaces loader failures instead of caching an empty catalog',
        () async {
      final provider = LanguagesProvider(
        languageLoader: () async => throw Exception('offline'),
      );
      addTearDown(provider.dispose);

      await pumpEventQueue(times: 3);

      expect(provider.languages, isEmpty);
      expect(provider.errorMessage, contains('offline'));
      expect(provider.isInitialized, isFalse);
    });

    test('force refresh can recover after a failed initial load', () async {
      var calls = 0;
      final provider = LanguagesProvider(
        languageLoader: () async {
          calls++;
          if (calls == 1) {
            throw Exception('offline');
          }
          return [_language('en'), _language('es')];
        },
      );
      addTearDown(provider.dispose);

      await pumpEventQueue(times: 3);
      expect(provider.errorMessage, isNotNull);

      await provider.refresh(force: true);

      expect(provider.languages.map((l) => l.code), ['en', 'es']);
      expect(provider.errorMessage, isNull);
      expect(provider.isInitialized, isTrue);
    });
  });
}
