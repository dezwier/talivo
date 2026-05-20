import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('exerciseWordInputScriptLabel', () {
    test('returns script name when language has multiple scripts', () {
      final label = exerciseWordInputScriptLabel(
        learningLemma: const {
          'language_code': 'ja',
          'language_script_count': 3,
          'script_name': 'Kanji',
          'script_code': 'kanji',
        },
        languageCode: 'ja',
      );

      expect(label, 'Kanji');
    });

    test('returns null for single-script languages', () {
      final label = exerciseWordInputScriptLabel(
        learningLemma: const {
          'language_code': 'en',
          'language_script_count': 1,
          'script_name': 'Latin',
        },
        languageCode: 'en',
      );

      expect(label, isNull);
    });

    test('humanizes script code when script name is missing', () {
      final label = exerciseWordInputScriptLabel(
        learningLemma: const {
          'language_code': 'ja',
          'language_script_count': 2,
          'script_code': 'hiragana',
        },
        languageCode: 'ja',
      );

      expect(label, 'Hiragana');
    });
    test('returns null when only script metadata is present for single-script language', () {
      final label = exerciseWordInputScriptLabel(
        learningLemma: const {
          'language_code': 'en',
          'language_script_count': 1,
          'script_name': 'Latin',
          'script_code': 'latin',
        },
        languageCode: 'en',
      );

      expect(label, isNull);
    });

    test('returns null when script name exists but language has one script', () {
      final label = exerciseWordInputScriptLabel(
        learningLemma: const {
          'language_code': 'fr',
          'script_name': 'Latin',
          'script_code': 'latin',
        },
        languageCode: 'fr',
      );

      expect(label, isNull);
    });
  });
}
