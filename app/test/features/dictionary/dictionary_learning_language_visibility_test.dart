import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_sort_language.dart';
import 'package:archipelago/src/features/shared/services/user_language_transition.dart';

void main() {
  group('visibleLanguageCodesForProfile', () {
    test('uses profile codes when catalog is empty', () {
      expect(
        visibleLanguageCodesForProfile(
          langNative: 'lt',
          langLearning: 'fr',
          catalogCodes: const {},
        ),
        ['lt', 'fr'],
      );
    });

    test('filters to catalog when catalog is ready', () {
      expect(
        visibleLanguageCodesForProfile(
          langNative: 'lt',
          langLearning: 'xx',
          catalogCodes: {'lt', 'fr', 'en'},
        ),
        ['lt'],
      );
    });

    test('omits duplicate when native equals learning', () {
      expect(
        visibleLanguageCodesForProfile(
          langNative: 'en',
          langLearning: 'en',
          catalogCodes: const {},
        ),
        ['en'],
      );
    });
  });

  group('frontFaceLanguageForAlphabeticalSort', () {
    test('prefers learning language when visible', () {
      expect(
        frontFaceLanguageForAlphabeticalSort(
          visibleLanguageCodesInOrder: const ['lt', 'fr'],
          sourceLanguageCode: 'lt',
          targetLanguageCode: 'fr',
        ),
        'fr',
      );
    });
  });
}
