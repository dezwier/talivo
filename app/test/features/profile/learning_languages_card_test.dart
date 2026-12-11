import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_languages_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

LanguageStat _stat(String code, {int words = 0, int graduated = 0}) =>
    LanguageStat(
      languageCode: code,
      lemmaCount: 0,
      exerciseCount: 0,
      lessonCount: 0,
      uniqueLearningWordsCount: words,
      uniqueWordsCount: graduated,
    );

const _names = {'es': 'Spanish', 'fr': 'French', 'de': 'German'};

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
      expect(entries[1].words, 300);
      expect(entries[1].graduated, 80);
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
      expect(loaded.single.words, 0);
      expect(loaded.single.graduated, 0);

      final unloaded = LearningLanguageEntry.build(
        currentCode: 'es',
        orderedCodes: const [],
        stats: null,
        nameFor: (code) => _names[code]!,
      );
      expect(unloaded.single.words, isNull);
    });
  });

  group('LearningLanguagesCard', () {
    const entries = [
      LearningLanguageEntry(
        languageCode: 'es',
        languageName: 'Spanish',
        words: 1284,
        graduated: 412,
        isCurrent: true,
      ),
      LearningLanguageEntry(
        languageCode: 'fr',
        languageName: 'French',
        words: 356,
        graduated: 87,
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
      expect(find.text(l10n.profileLanguagesWords), findsOneWidget);
      expect(find.text(l10n.profileLanguagesGraduated), findsOneWidget);
      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('412'), findsOneWidget);
      expect(find.text('356'), findsOneWidget);
      expect(find.text('87'), findsOneWidget);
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

    testWidgets('shows the empty state without column headers', (tester) async {
      await pumpLocalizedApp(
        tester,
        const LearningLanguagesCard(entries: []),
        locale: const Locale('en'),
      );
      expect(find.text(l10n.profileLanguagesEmpty), findsOneWidget);
      expect(find.text(l10n.profileLanguagesWords), findsNothing);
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
