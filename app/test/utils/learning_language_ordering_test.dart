import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('compareLanguageLearningSortMetrics', () {
    test('sorts words learned, then graduated, learning, made', () {
      const highWords = LanguageLearningSortMetrics(
        wordsLearned: 100,
        graduated: 0,
        learning: 0,
        made: 0,
      );
      const lowWords = LanguageLearningSortMetrics(
        wordsLearned: 50,
        graduated: 99,
        learning: 99,
        made: 99,
      );
      expect(
        compareLanguageLearningSortMetrics(highWords, lowWords),
        lessThan(0),
      );

      const a = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 5,
        learning: 1,
        made: 0,
      );
      const b = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 4,
        learning: 99,
        made: 99,
      );
      expect(compareLanguageLearningSortMetrics(a, b), lessThan(0));

      const c = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 5,
        learning: 8,
        made: 0,
      );
      const d = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 5,
        learning: 7,
        made: 99,
      );
      expect(compareLanguageLearningSortMetrics(c, d), lessThan(0));

      const e = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 5,
        learning: 8,
        made: 3,
      );
      const f = LanguageLearningSortMetrics(
        wordsLearned: 10,
        graduated: 5,
        learning: 8,
        made: 2,
      );
      expect(compareLanguageLearningSortMetrics(e, f), lessThan(0));
    });
  });

  group('orderedProfileLanguageCodes', () {
    test('only includes languages with learned > 0, sorted by metrics', () {
      final codes = orderedProfileLanguageCodes(
        sortMetrics: sortMetricsFromLanguageStats([
          LanguageStat(
            languageCode: 'es',
            lemmaCount: 1,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 5,
          ),
          LanguageStat(
            languageCode: 'fr',
            lemmaCount: 1,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 20,
          ),
          LanguageStat(
            languageCode: 'de',
            lemmaCount: 0,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 99,
            graduatedCount: 10,
            cardsMade: 5,
          ),
        ]),
      );

      expect(codes, ['fr', 'es']);
    });
  });

  group('buildLearningLanguageOrderedItems', () {
    test('puts learned > 0 first sorted by metrics, rest alphabetical', () {
      final languages = [
        Language(code: 'de', name: 'German', hasGender: false, hasMultipleArticles: false, hasTts: true),
        Language(code: 'es', name: 'Spanish', hasGender: false, hasMultipleArticles: false, hasTts: true),
        Language(code: 'fr', name: 'French', hasGender: false, hasMultipleArticles: false, hasTts: true),
        Language(code: 'it', name: 'Italian', hasGender: false, hasMultipleArticles: false, hasTts: true),
      ];
      final items = buildLearningLanguageOrderedItems(
        languages: languages,
        sortMetrics: {
          'es': const LanguageLearningSortMetrics(learning: 1, wordsLearned: 5),
          'fr': const LanguageLearningSortMetrics(learning: 1, wordsLearned: 20),
        },
        displayName: (l) => l.name,
      );

      expect(items.length, 5);
      expect((items[0] as Language).code, 'fr');
      expect((items[1] as Language).code, 'es');
      expect(items[2], isA<LearningLanguageDividerItem>());
      expect((items[3] as Language).code, 'de');
      expect((items[4] as Language).code, 'it');
    });
  });
}
