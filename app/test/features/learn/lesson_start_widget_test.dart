import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_tour_keys.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('the top card and the bins card draw avatar-style art, no photo', (tester) async {
    setTestViewSize(tester, const Size(800, 2200));
    await pumpLocalizedApp(
      tester,
      LessonStartWidget(
        cardCount: 0,
        totalConceptsCount: 0,
        filteredConceptsCount: 0,
        conceptsWithBothLanguagesCount: 0,
        conceptsWithoutCardsCount: 0,
        dueCardsCount: 0,
        cardsToLearn: 10,
        cardMode: 'learned',
        leitnerDistribution: LeitnerDistribution(languageCode: 'hr', distribution: const [], newConceptsCount: 100),
        userId: 1,
        onGenerateAndStartLesson: (_, __) async {},
        isOnline: true,
      ),
      scrollable: true,
      width: 600,
    );
    await tester.pumpAndSettle();

    final top = find.descendant(of: find.byType(CourseHubLandscapeCard), matching: find.byType(AvatarStyleBackdrop));
    expect(top, findsOneWidget);
    expect(tester.widget<AvatarStyleBackdrop>(top).seed, kLearnHubArtSeed);

    final bins = find.byWidgetPredicate((w) => w is AvatarStyleBackdrop && w.seed == kLearnHubBinsArtSeed);
    expect(bins, findsOneWidget);
    final faint = tester.widget<Opacity>(find.ancestor(of: bins, matching: find.byType(Opacity)).first);
    expect(faint.opacity, 0.24);

    expect(find.byWidgetPredicate((w) => w is Image && w.image is AssetImage), findsNothing);
  });

  testWidgets('the app tour can point at the Start learning card',
      (tester) async {
    setTestViewSize(tester, const Size(800, 2200));
    await pumpLocalizedApp(
      tester,
      LessonStartWidget(
        cardCount: 0,
        totalConceptsCount: 0,
        filteredConceptsCount: 0,
        conceptsWithBothLanguagesCount: 0,
        conceptsWithoutCardsCount: 0,
        dueCardsCount: 0,
        cardsToLearn: 10,
        cardMode: 'learned',
        leitnerDistribution: LeitnerDistribution(
            languageCode: 'hr', distribution: const [], newConceptsCount: 100),
        userId: 1,
        onGenerateAndStartLesson: (_, __) async {},
        isOnline: true,
      ),
      scrollable: true,
      width: 600,
    );
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(LessonStartWidget)))!;
    final card = find.byKey(LearnHubTourKeys.startLearning);
    expect(card, findsOneWidget);
    expect(
        find.descendant(of: card, matching: find.text(l10n.learnHubStartLearn)),
        findsOneWidget);
  });

  testWidgets(
    'new-lesson scenario is tappable when cardCount is 0 but Leitner shows new cards',
    (tester) async {
      setTestViewSize(tester, const Size(800, 2200));

      final dist = LeitnerDistribution(
        languageCode: 'en',
        distribution: const [],
        newConceptsCount: 4,
      );

      await pumpLocalizedApp(
        tester,
        LessonStartWidget(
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
          onFilterPressed: () {},
          isOnline: true,
        ),
        scrollable: true,
        width: 600,
        textScale: 0.85,
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(LessonStartWidget));
      final l10n = AppLocalizations.of(context)!;
      final learnStartFinder =
          find.byKey(const ValueKey<String>('learn-hub-learn-start'));
      final reviewMiniFinder =
          find.byKey(const ValueKey<String>('learn-hub-review'));

      expect(learnStartFinder, findsOneWidget);
      expect(tester.widget<InkWell>(learnStartFinder).onTap, isNotNull);
      expect(find.text(l10n.learnHubLearnNewTitle(4)), findsOneWidget);
      expect(find.text(l10n.learnHubLearnNewAvailable(4)), findsOneWidget);
      expect(find.text(l10n.learnHubStartLearn), findsOneWidget);
      expect(find.text(l10n.learnHubStartReview), findsNothing);
      expect(reviewMiniFinder, findsOneWidget);
      expect(tester.widget<InkWell>(reviewMiniFinder).onTap, isNull);
      expect(
        tester
            .widget<InkWell>(
              find.byKey(const ValueKey<String>('learn-hub-practice')),
            )
            .onTap,
        isNull,
      );
      expect(find.text(l10n.learnHubPracticeChooseAny), findsOneWidget);
      expect(find.text(l10n.learnHubLearningBins), findsOneWidget);
      expect(
        tester.getTopLeft(learnStartFinder).dy,
        lessThan(tester.getTopLeft(find.text(l10n.learnHubLearningBins)).dy),
      );
      expect(find.text(l10n.learnHubReviewTitle(0)), findsOneWidget);
      expect(find.text(l10n.navCreate), findsNothing);
      expect(find.byTooltip(l10n.filterFiltersTitle), findsOneWidget);
      expect(find.byTooltip(l10n.learnHowToUseLearn), findsNothing);
      expect(
        tester.getTopLeft(reviewMiniFinder).dx,
        lessThan(
          tester
              .getTopLeft(
                  find.byKey(const ValueKey<String>('learn-hub-practice')))
              .dx,
        ),
      );
      expect(
        tester.getTopLeft(reviewMiniFinder).dy,
        greaterThan(tester.getTopLeft(learnStartFinder).dy),
      );

      TextStyle? styleOf(String text) {
        return tester.widget<Text>(find.text(text)).style;
      }

      expect(
        styleOf(l10n.learnHubLearnNewTitle(4))?.fontWeight,
        FontWeight.w800,
      );
      expect(styleOf(l10n.learnHubReviewTitle(0))?.fontWeight, FontWeight.w500);
      expect(
        styleOf(l10n.learnStartPracticeLearnedCards)?.fontWeight,
        FontWeight.w500,
      );

      bool ellipsizes(String text) {
        return tester.widget<Text>(find.text(text)).overflow ==
            TextOverflow.ellipsis;
      }

      expect(ellipsizes(l10n.learnHubReviewTitle(0)), isFalse);
      expect(ellipsizes(l10n.learnStartPracticeLearnedCards), isFalse);
      expect(ellipsizes(l10n.learnHubPracticeChooseAny), isFalse);
    },
  );

  testWidgets('learn tips start on review and skip the overview',
      (tester) async {
    setTestViewSize(tester, const Size(800, 2200));

    final dist = LeitnerDistribution(
      languageCode: 'en',
      distribution: const [],
      newConceptsCount: 4,
    );

    Widget host(int tutorialRunId) {
      return localizedApp(
        SingleChildScrollView(
          child: LessonStartWidget(
            tutorialRunId: tutorialRunId,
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
            onFilterPressed: () {},
            isOnline: true,
          ),
        ),
      );
    }

    await tester.pumpWidget(host(0));
    await tester.pumpAndSettle();
    await tester.pumpWidget(host(1));
    await tester.pump();
    await tester.pump();

    final context = tester.element(find.byType(LessonStartWidget));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.learnTutorialDueButton), findsOneWidget);
    expect(find.text(l10n.learnTutorialIntro), findsNothing);
    expect(find.text(l10n.learnTutorialCounters), findsNothing);

    await tester.tap(find.text(l10n.commonTutorialNext));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.learnTutorialLearnBinButton), findsOneWidget);

    await tester.tap(find.text(l10n.commonTutorialNext));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.learnTutorialPracticeButton), findsOneWidget);
  });

  testWidgets('leitner loading shows a pulsing hub without a spinner',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      const SingleChildScrollView(
        child: LessonStartWidget(
          cardCount: 0,
          totalConceptsCount: 0,
          filteredConceptsCount: 0,
          conceptsWithBothLanguagesCount: 0,
          conceptsWithoutCardsCount: 0,
          dueCardsCount: 0,
          cardsToLearn: 10,
          cardMode: 'learned',
          isLoadingLeitner: true,
          userId: 1,
          isOnline: true,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey<String>('learn-hub-learn')), findsNothing);
  });

  testWidgets(
    'session stats refreshing pulses counts and starts with an in-place loader',
    (tester) async {
      setTestViewSize(tester, const Size(800, 2200));

      final dist = LeitnerDistribution(
        languageCode: 'en',
        distribution: [
          LeitnerBinData(bin: 1, count: 7, countDue: 7, countNotDue: 0),
        ],
        newConceptsCount: 4,
      );
      final started = Completer<void>();

      await pumpLocalizedApp(
        tester,
        SingleChildScrollView(
          child: SizedBox(
            width: 600,
            child: LessonStartWidget(
              cardCount: 7,
              totalConceptsCount: 11,
              filteredConceptsCount: 11,
              conceptsWithBothLanguagesCount: 11,
              conceptsWithoutCardsCount: 0,
              dueCardsCount: 7,
              cardsToLearn: 10,
              cardMode: 'learned',
              leitnerDistribution: dist,
              userId: 1,
              sessionStatsRefreshing: true,
              isLessonReady: (_) => false,
              onGenerateAndStartLesson: (_, __) => started.future,
              onFilterPressed: () {},
              isOnline: true,
            ),
          ),
        ),
      );
      await tester.pump();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(LessonStartWidget)),
      )!;
      expect(find.text(l10n.learnHubStartReview), findsOneWidget);
      expect(find.byType(HubInPlaceText), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('learn-hub-review-start')),
      );
      await tester.pump();

      expect(find.text(l10n.learnHubStartReview), findsNothing);
      expect(
        find.byKey(const ValueKey<String>(HubInPlaceButtonLoader.keyName)),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);

      started.complete();
      await tester.pump();
    },
  );
}
