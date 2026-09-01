import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets(
    'new-lesson scenario is tappable when cardCount is 0 but Leitner shows new cards',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(800, 2200);
      tester.view.devicePixelRatio = 1.0;

      final dist = LeitnerDistribution(
        languageCode: 'en',
        distribution: const [],
        newConceptsCount: 4,
      );

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(0.85),
              ),
              child: child!,
            );
          },
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: LessonStartWidget(
                  cardCount: 0,
                  totalConceptsCount: 0,
                  filteredConceptsCount: 0,
                  conceptsWithBothLanguagesCount: 0,
                  conceptsWithoutCardsCount: 0,
                  dueCardsCount: 0,
                  cardsToLearn: 10,
                  cardMode: 'learned',
                  leitnerDistribution: dist,
                  userId: 1,
                  onGenerateAndStartLesson: (_, __) async {},
                  onCreatePressed: () {},
                  isOnline: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(LessonStartWidget));
      final l10n = AppLocalizations.of(context)!;
      final newCardsButtonFinder =
          find.widgetWithText(InkWell, l10n.learnStartNewCards);

      expect(newCardsButtonFinder, findsOneWidget);
      expect(
        tester.widget<InkWell>(newCardsButtonFinder).onTap,
        isNotNull,
      );
      expect(
        find.descendant(
          of: newCardsButtonFinder,
          matching: find.text('4'),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.learnStartNewCardsSmallPrint(
            LessonScenarioRegistry.newCards.cardsToLearn,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(InkWell, l10n.learnStartPracticeLearnedCards),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(InkWell, l10n.learnStartReviewDueCards),
        findsOneWidget,
      );
      final createButtonFinder = find.widgetWithText(InkWell, l10n.navCreate);
      expect(createButtonFinder, findsOneWidget);
      expect(
        find.text(l10n.learnStartCreateCardsSmallPrint),
        findsOneWidget,
      );
      expect(
        tester.getSize(createButtonFinder).height,
        tester.getSize(newCardsButtonFinder).height,
      );
      expect(
        tester.getTopLeft(createButtonFinder).dy,
        closeTo(tester.getTopLeft(newCardsButtonFinder).dy, 1),
      );
      expect(
        tester.getTopLeft(createButtonFinder).dx,
        lessThan(tester.getTopLeft(newCardsButtonFinder).dx),
      );
      expect(find.byTooltip(l10n.learnHowToUseLearn), findsOneWidget);
    },
  );
}
