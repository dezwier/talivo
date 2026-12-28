import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';
import 'package:flutter_test/flutter_test.dart';

Language _lang(
  String code,
  String name, {
  String category = 'living',
}) {
  return Language(
    code: code,
    name: name,
    hasGender: false,
    hasMultipleArticles: false,
    hasTts: true,
    category: category,
  );
}

void main() {
  group('compareLanguageLearningSortMetrics', () {
    test('sorts graduated words, then learning words', () {
      const highWords = LanguageLearningSortMetrics(
        wordsLearned: 100,
        learning: 0,
      );
      const lowWords = LanguageLearningSortMetrics(
        wordsLearned: 50,
        learning: 99,
      );
      expect(
        compareLanguageLearningSortMetrics(highWords, lowWords),
        lessThan(0),
      );

      const a = LanguageLearningSortMetrics(
        wordsLearned: 10,
        learning: 8,
      );
      const b = LanguageLearningSortMetrics(
        wordsLearned: 10,
        learning: 7,
      );
      expect(compareLanguageLearningSortMetrics(a, b), lessThan(0));
    });
  });

  group('orderedProfileLanguageCodes', () {
    test(
        'includes languages with graduated or learning words, sorted by metrics',
        () {
      final codes = orderedProfileLanguageCodes(
        sortMetrics: sortMetricsFromLanguageStats([
          LanguageStat(
            languageCode: 'es',
            lemmaCount: 1,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 5,
            uniqueLearningWordsCount: 1,
          ),
          LanguageStat(
            languageCode: 'fr',
            lemmaCount: 1,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 20,
            uniqueLearningWordsCount: 1,
          ),
          LanguageStat(
            languageCode: 'de',
            lemmaCount: 0,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 99,
            uniqueLearningWordsCount: 0,
          ),
          LanguageStat(
            languageCode: 'it',
            lemmaCount: 0,
            exerciseCount: 0,
            lessonCount: 0,
            uniqueWordsCount: 0,
            uniqueLearningWordsCount: 0,
          ),
        ]),
      );

      expect(codes, ['de', 'fr', 'es']);
    });
  });

  test('phrases count towards the order, as sentence cards did inside the word counts', () {
    LanguageStat stat(String code, {int words = 0, int phrases = 0, int learning = 0, int learningPhrases = 0}) =>
        LanguageStat(
          languageCode: code,
          lemmaCount: 0,
          exerciseCount: 0,
          lessonCount: 0,
          uniqueWordsCount: words,
          uniqueLearningWordsCount: learning,
          phrasesGraduatedCount: phrases,
          phrasesLearningCount: learningPhrases,
        );
    final codes = orderedProfileLanguageCodes(
      sortMetrics: sortMetricsFromLanguageStats([
        stat('es', words: 2),
        stat('fr', words: 1, phrases: 500),
        stat('de', learningPhrases: 3), // phrases only, none graduated
        stat('it', learning: 2),
      ]),
    );
    expect(codes, ['fr', 'es', 'de', 'it']);
  });

  group('buildLearningLanguageOrderedItems', () {
    final languages = [
      _lang('de', 'German'),
      _lang('es', 'Spanish'),
      _lang('fr', 'French'),
      _lang('it', 'Italian'),
      _lang('la', 'Latin', category: 'ancient'),
      _lang('ev', 'Sindarin', category: 'fictional'),
    ];

    test(
        'uses singular learning header and repeats languages in their category',
        () {
      final items = buildLearningLanguageOrderedItems(
        languages: languages,
        sortMetrics: {
          'es': const LanguageLearningSortMetrics(learning: 1, wordsLearned: 5),
        },
        displayName: (l) => l.name,
      );

      expect(items[0], isA<LearningLanguageSectionHeader>());
      final learningHeader = items[0] as LearningLanguageSectionHeader;
      expect(learningHeader.section, LanguageMenuSection.learning);
      expect(learningHeader.itemCount, 1);
      expect(learningHeader.showDividerAbove, isFalse);
      expect((items[1] as Language).code, 'es');

      expect(items[2], isA<LearningLanguageSectionHeader>());
      final livingHeader = items[2] as LearningLanguageSectionHeader;
      expect(livingHeader.section, LanguageMenuSection.living);
      expect(livingHeader.showDividerAbove, isTrue);
      expect(
        items.whereType<Language>().map((l) => l.code).toList(),
        ['es', 'fr', 'de', 'it', 'es', 'la', 'ev'],
      );
      expect((items[3] as Language).code, 'fr');
      expect((items[4] as Language).code, 'de');
      expect((items[5] as Language).code, 'it');
      expect((items[6] as Language).code, 'es');

      final ancientHeader = items[7] as LearningLanguageSectionHeader;
      expect(ancientHeader.section, LanguageMenuSection.ancient);
      expect(ancientHeader.showDividerAbove, isTrue);
      expect((items[8] as Language).code, 'la');

      final fictionalHeader = items[9] as LearningLanguageSectionHeader;
      expect(fictionalHeader.section, LanguageMenuSection.fictional);
      expect((items[10] as Language).code, 'ev');
    });

    test(
        'uses plural learning header when two or more languages are in progress',
        () {
      final items = buildLearningLanguageOrderedItems(
        languages: languages,
        sortMetrics: {
          'es': const LanguageLearningSortMetrics(learning: 1, wordsLearned: 5),
          'fr':
              const LanguageLearningSortMetrics(learning: 1, wordsLearned: 20),
        },
        displayName: (l) => l.name,
      );

      final learningHeader = items[0] as LearningLanguageSectionHeader;
      expect(learningHeader.section, LanguageMenuSection.learning);
      expect(learningHeader.itemCount, 2);
      expect((items[1] as Language).code, 'fr');
      expect((items[2] as Language).code, 'es');
      expect((items[3] as LearningLanguageSectionHeader).section,
          LanguageMenuSection.living);
    });

    test(
        'groups by category without a learning section when sortMetrics is null',
        () {
      final items = buildLearningLanguageOrderedItems(
        languages: languages,
        displayName: (l) => l.name,
      );

      final headers = items.whereType<LearningLanguageSectionHeader>().toList();
      expect(
        headers.map((h) => h.section).toList(),
        [
          LanguageMenuSection.living,
          LanguageMenuSection.ancient,
          LanguageMenuSection.fictional,
        ],
      );
      expect(headers.first.showDividerAbove, isFalse);
      expect(headers[1].showDividerAbove, isTrue);
      expect(items.whereType<Language>().map((l) => l.code).toList(), [
        'fr',
        'de',
        'it',
        'es',
        'la',
        'ev',
      ]);
    });

    test('omits empty category sections', () {
      final items = buildLearningLanguageOrderedItems(
        languages: [_lang('de', 'German'), _lang('fr', 'French')],
        displayName: (l) => l.name,
      );

      expect(
        items.whereType<LearningLanguageSectionHeader>().map((h) => h.section),
        [LanguageMenuSection.living],
      );
    });
  });
}
