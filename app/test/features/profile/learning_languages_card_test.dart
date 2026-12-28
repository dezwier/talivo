import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_languages_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

LanguageStat _stat(
  String code, {
  int words = 0,
  int graduated = 0,
  bool hasSymbols = false,
  int symbols = 0,
  bool hasRules = false,
  int rules = 0,
  int rulesGraduated = 0,
  int phrases = 0,
  int phrasesGraduated = 0,
}) =>
    LanguageStat(
      languageCode: code,
      lemmaCount: 0,
      exerciseCount: 0,
      lessonCount: 0,
      uniqueLearningWordsCount: words,
      uniqueWordsCount: graduated,
      hasSymbols: hasSymbols,
      symbolsLearningCount: symbols,
      hasRules: hasRules,
      rulesLearningCount: rules,
      rulesGraduatedCount: rulesGraduated,
      phrasesLearningCount: phrases,
      phrasesGraduatedCount: phrasesGraduated,
    );

String _count(WidgetTester tester, String code, String subject) => tester
    .widget<Text>(find.descendant(
        of: find.byKey(ValueKey<String>(LearningLanguagesCard.countKey(code, subject))),
        matching: find.byType(Text)))
    .data!;

const _names = {'es': 'Spanish', 'fr': 'French', 'de': 'German', 'jp': 'Japanese'};

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  group('LearningLanguageEntry.build', () {
    test('puts the current language first, then keeps the activity order', () {
      final entries = LearningLanguageEntry.build(
        currentCode: 'DE ',
        orderedCodes: const ['fr', 'de', 'es'],
        stats: [
          _stat('fr', words: 300, graduated: 80),
          _stat('de', words: 40),
          _stat('es', words: 10, graduated: 2),
        ],
        nameFor: (code) => _names[code]!,
      );
      expect(entries.map((e) => e.languageCode), ['de', 'fr', 'es']);
      expect(entries.map((e) => e.isCurrent), [true, false, false]);
      expect(entries[1].words!.learning, 300);
      expect(entries[1].words!.graduated, 80);
      expect(entries[1].symbols, isNull, reason: 'French has no symbols to learn');
      expect(entries.first.languageName, 'German');
    });

    test('a current language without stats shows zero; unloaded is unknown',
        () {
      final loaded = LearningLanguageEntry.build(
        currentCode: 'es',
        orderedCodes: const [],
        stats: const [],
        nameFor: (code) => _names[code]!,
      );
      expect(loaded.single.words!.learning, 0);
      expect(loaded.single.words!.graduated, 0);

      final unloaded = LearningLanguageEntry.build(
        currentCode: 'es',
        orderedCodes: const [],
        stats: null,
        nameFor: (code) => _names[code]!,
      );
      expect(unloaded.single.words, isNull);
      expect(unloaded.single.isLoaded, isFalse);
    });

    test('symbols and rules come with the languages that have them; one learned in those only is listed too', () {
      final entries = LearningLanguageEntry.build(
        currentCode: 'es',
        orderedCodes: const ['es'],
        stats: [
          _stat('es', words: 10, hasRules: true, rules: 7, rulesGraduated: 2),
          _stat('jp', hasSymbols: true, symbols: 46),
          _stat('fr'),
        ],
        nameFor: (code) => _names[code]!,
      );
      expect(entries.map((e) => e.languageCode), ['es', 'jp']);
      expect((entries[0].rules!.learning, entries[0].rules!.graduated), (7, 2));
      expect(entries[0].symbols, isNull);
      expect(entries[1].symbols!.learning, 46);
      expect(entries[1].rules, isNull);
    });
  });

  test('phrases are counted beside the words; a language learned in phrases only is listed too', () {
    final entries = LearningLanguageEntry.build(
      currentCode: 'es',
      orderedCodes: const ['es'],
      stats: [_stat('es', words: 10, phrases: 6, phrasesGraduated: 1), _stat('fr', phrases: 3)],
      nameFor: (code) => _names[code]!,
    );
    expect(entries.map((e) => e.languageCode), ['es', 'fr']);
    expect((entries[0].phrases!.learning, entries[0].phrases!.graduated), (6, 1));
    expect(entries[1].phrases!.learning, 3);
  });

  test('a response without the phrases counts reads them as zero', () {
    final stat = LanguageStat.fromJson(
        {'language_code': 'es', 'lemma_count': 1, 'exercise_count': 0, 'lesson_count': 0});
    expect((stat.phrasesLearningCount, stat.phrasesGraduatedCount), (0, 0));
    final again = LanguageStat.fromJson(
        _stat('es', phrases: 5, phrasesGraduated: 2).toJson()); // the profile's device cache
    expect((again.phrasesLearningCount, again.phrasesGraduatedCount), (5, 2));
  });

  group('LearningLanguagesCard', () {
    const entries = [
      LearningLanguageEntry(
        languageCode: 'es',
        languageName: 'Spanish',
        words: SubjectCount(learning: 1284, graduated: 412),
        rules: SubjectCount(learning: 30, graduated: 4),
        isCurrent: true,
      ),
      LearningLanguageEntry(
        languageCode: 'fr',
        languageName: 'French',
        words: SubjectCount(learning: 356, graduated: 87),
      ),
    ];

    testWidgets('lists languages in order with counts and marks the current',
        (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: entries),
        locale: const Locale('en'),
      );

      expect(find.text(l10n.profileLanguagesTitle), findsOneWidget);
      expect(find.text(l10n.studyModeVocabulary), findsOneWidget);
      expect(find.text(l10n.studyModeTheory), findsOneWidget);
      expect(find.text(l10n.studyModeSymbols), findsNothing, reason: 'no listed language has symbols');
      expect(_count(tester, 'es', 'words'), '412');
      expect(_count(tester, 'es', 'rules'), '4');
      expect(_count(tester, 'fr', 'words'), '87');
      expect(_count(tester, 'fr', 'rules'), '', reason: 'French has no rules: no number');
      expect(find.text(l10n.profileLanguagesCurrent), findsOneWidget);

      final spanish = tester.getTopLeft(find.text('Spanish'));
      final french = tester.getTopLeft(find.text('French'));
      expect(spanish.dy, lessThan(french.dy));
      // "Learning now" belongs to the Spanish row, above French.
      expect(
        tester.getTopLeft(find.text(l10n.profileLanguagesCurrent)).dy,
        lessThan(french.dy),
      );
    });

    testWidgets('graduated counts come first when anything is graduated; the switch shows those in play',
        (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: [
          ...entries,
          LearningLanguageEntry(
            languageCode: 'de',
            languageName: 'German',
            words: SubjectCount(learning: 9, graduated: 0),
          ),
        ]),
        locale: const Locale('en'),
      );
      expect(_count(tester, 'es', 'words'), '412');
      expect(_count(tester, 'es', 'rules'), '4');
      expect(_count(tester, 'fr', 'words'), '87');
      expect(find.text('German'), findsNothing, reason: 'nothing graduated in German');

      await tester.tap(find.byKey(const ValueKey<String>(LearningLanguagesCard.learningKey)));
      await tester.pumpAndSettle();
      expect(_count(tester, 'es', 'words'), '1,284');
      expect(_count(tester, 'de', 'words'), '9');

      await tester.tap(find.byKey(const ValueKey<String>(LearningLanguagesCard.graduatedKey)));
      await tester.pumpAndSettle();
      expect(find.text('German'), findsNothing);
    });

    testWidgets('with nothing graduated anywhere the counts in play come first', (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: [
          LearningLanguageEntry(
            languageCode: 'de',
            languageName: 'German',
            words: SubjectCount(learning: 9, graduated: 0),
            isCurrent: true,
          ),
        ]),
        locale: const Locale('en'),
      );
      expect(_count(tester, 'de', 'words'), '9');
      await tester.tap(find.byKey(const ValueKey<String>(LearningLanguagesCard.graduatedKey)));
      await tester.pumpAndSettle();
      expect(find.text('German'), findsNothing);
      expect(find.text(l10n.profileLanguagesEmpty), findsOneWidget);
    });

    testWidgets('three numbers fit beside a long language name on a small phone', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: [
          LearningLanguageEntry(
            languageCode: 'jp',
            languageName: 'Japanese (Traditional Long Name)',
            symbols: SubjectCount(learning: 2136, graduated: 1200),
            words: SubjectCount(learning: 12840, graduated: 4120),
            rules: SubjectCount(learning: 310, graduated: 40),
            isCurrent: true,
          ),
        ]),
        locale: const Locale('de'),
      );
      expect(tester.takeException(), isNull);
      expect(_count(tester, 'jp', 'symbols'), '1.200');
    });

    testWidgets('a language row has a Phrases column after Words', (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: [
          LearningLanguageEntry(
            languageCode: 'es',
            languageName: 'Spanish',
            words: SubjectCount(learning: 10, graduated: 4),
            phrases: SubjectCount(learning: 7, graduated: 2),
          ),
        ]),
        locale: const Locale('en'),
      );
      expect(_count(tester, 'es', 'phrases'), '2');
      expect(tester.getCenter(find.text(l10n.studyModeVocabulary)).dx,
          lessThan(tester.getCenter(find.text(l10n.studyModePhrases)).dx));
    });

    testWidgets('four numbers fit on a 320 pixel phone, inside the profile margins', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(horizontalMargin: 16, entries: [
          LearningLanguageEntry(
            languageCode: 'jp',
            languageName: 'Japanese (Traditional Long Name)',
            symbols: SubjectCount(learning: 2136, graduated: 1200),
            words: SubjectCount(learning: 12840, graduated: 12840),
            phrases: SubjectCount(learning: 12840, graduated: 12840),
            rules: SubjectCount(learning: 310, graduated: 40),
            isCurrent: true,
          ),
        ]),
        locale: const Locale('de'),
      );
      expect(tester.takeException(), isNull);
      expect(_count(tester, 'jp', 'phrases'), '12.840');
      expect(tester.getSize(find.text('Japanese (Traditional Long Name)')).width, greaterThan(30));
      // Each number stays inside its column.
      for (final subject in ['symbols', 'words', 'phrases', 'rules']) {
        final column = find.byKey(ValueKey<String>(LearningLanguagesCard.countKey('jp', subject)));
        final number = tester.getRect(find.descendant(of: column, matching: find.byType(Text)));
        expect(number.left, greaterThanOrEqualTo(tester.getRect(column).left - 0.01));
        expect(number.right, lessThanOrEqualTo(tester.getRect(column).right + 0.01));
        expect(number.height, lessThan(30), reason: 'one line');
      }
      // Neighbouring numbers, and neighbouring headers, do not touch.
      void expectGaps(List<Finder> texts) {
        for (var i = 1; i < texts.length; i++) {
          expect(tester.getRect(texts[i]).left - tester.getRect(texts[i - 1]).right, greaterThanOrEqualTo(3.9));
        }
      }

      expectGaps([
        for (final subject in ['symbols', 'words', 'phrases', 'rules'])
          find.descendant(
              of: find.byKey(ValueKey<String>(LearningLanguagesCard.countKey('jp', subject))),
              matching: find.byType(Text)),
      ]);
      final de = lookupAppLocalizations(const Locale('de'));
      expectGaps([
        for (final label in [de.studyModeSymbols, de.studyModeVocabulary, de.studyModePhrases, de.studyModeTheory])
          find.text(label),
      ]);
    });

    testWidgets('shows the empty state without column headers', (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: []),
        locale: const Locale('en'),
      );
      expect(find.text(l10n.profileLanguagesEmpty), findsOneWidget);
      expect(find.text(l10n.studyModeVocabulary), findsNothing);
    });

    testWidgets('loading keeps rows in place with placeholders',
        (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: [], isLoading: true),
        locale: const Locale('en'),
      );
      expect(find.byType(ProfileInPlacePlaceholder), findsWidgets);
      expect(find.text(l10n.profileLanguagesEmpty), findsNothing);
    });

    testWidgets('long press offers delete only when allowed', (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: entries),
        locale: const Locale('en'),
      );
      await tester.longPress(find.text('French'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    });

    testWidgets('long press, delete and confirm removes that language',
        (tester) async {
      final deleted = <String>[];
      await pumpLocalizedApp(
        tester,
        LearningLanguagesCard(
          entries: entries,
          onDeleteLanguageProgress: (code) async {
            deleted.add(code);
            return true;
          },
        ),
        locale: const Locale('en'),
      );
      final deleteButton = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButton.hitTestable(), findsNothing);
      await tester.longPress(find.text('French'));
      await tester.pumpAndSettle();
      expect(deleteButton.hitTestable(), findsOneWidget);

      await tester.tap(deleteButton.hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.profileDeleteLanguageProgressTitle('French')),
        findsOneWidget,
      );
      await tester.tap(find.text(l10n.commonDeleteButton));
      await tester.pumpAndSettle();
      expect(deleted, ['fr']);
      // Let the confirmation snackbar expire so no timer outlives the tree.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });
  });
}
