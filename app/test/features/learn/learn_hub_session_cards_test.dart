import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_today_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

void main() {
  Future<AppLocalizations> pumpCards(
    WidgetTester tester, {
    required int dueCount,
    int newAvailableCount = 4,
    bool countsRefreshing = false,
    bool started = true,
    int practiceEligibleCount = 2,
    LessonScenario? startingScenario,
  }) async {
    setTestViewSize(tester, const Size(800, 1400));

    await pumpLocalizedApp(
      tester,
      SingleChildScrollView(
        child: LearnHubSessionCards(
          dueCount: dueCount,
          newAvailableCount: newAvailableCount,
          practiceEligibleCount: practiceEligibleCount,
          masteredFraction: 0.25,
          started: started,
          canStart: true,
          countsRefreshing: countsRefreshing,
          startingScenario: startingScenario,
          onReview: () {},
          onLearn: () {},
          onPractice: () {},
        ),
      ),
    );
    if (countsRefreshing || startingScenario != null) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
    return AppLocalizations.of(
      tester.element(find.byType(LearnHubSessionCards)),
    )!;
  }

  testWidgets('due cards keep review on the large card', (tester) async {
    final l10n = await pumpCards(tester, dueCount: 7);

    final reviewStart =
        find.byKey(const ValueKey<String>('learn-hub-review-start'));
    final learnMini = find.byKey(const ValueKey<String>('learn-hub-learn'));

    expect(reviewStart, findsOneWidget);
    expect(tester.widget<InkWell>(reviewStart).onTap, isNotNull);
    expect(find.text(l10n.learnHubStartReview), findsOneWidget);
    expect(find.text(l10n.learnHubStartLearn), findsNothing);
    expect(find.text(l10n.learnHubReviewTitle(7)), findsOneWidget);
    expect(learnMini, findsOneWidget);
    expect(tester.widget<InkWell>(learnMini).onTap, isNotNull);
    expect(
      tester.getTopLeft(learnMini).dy,
      greaterThan(tester.getTopLeft(reviewStart).dy),
    );
    expect(
      tester
          .widget<Text>(find.text(l10n.learnHubReviewTitle(7)))
          .style
          ?.fontWeight,
      FontWeight.w800,
    );
    expect(
      tester
          .widget<Text>(find.text(l10n.learnHubLearnNewTitle(4)))
          .style
          ?.fontWeight,
      FontWeight.w600,
    );
  });

  testWidgets('zero due swaps learn onto the large card and disables review',
      (tester) async {
    final l10n = await pumpCards(tester, dueCount: 0);

    final learnStart =
        find.byKey(const ValueKey<String>('learn-hub-learn-start'));
    final reviewMini = find.byKey(const ValueKey<String>('learn-hub-review'));

    expect(learnStart, findsOneWidget);
    expect(tester.widget<InkWell>(learnStart).onTap, isNotNull);
    expect(find.text(l10n.learnHubStartLearn), findsOneWidget);
    expect(find.text(l10n.learnHubStartReview), findsNothing);
    expect(find.text(l10n.learnHubNothingDue), findsOneWidget);
    expect(reviewMini, findsOneWidget);
    expect(tester.widget<InkWell>(reviewMini).onTap, isNull);
    expect(
      tester.getTopLeft(reviewMini).dy,
      greaterThan(tester.getTopLeft(learnStart).dy),
    );
    expect(
      tester
          .widget<Text>(find.text(l10n.learnHubLearnNewTitle(4)))
          .style
          ?.fontWeight,
      FontWeight.w800,
    );
    expect(
      tester
          .widget<Text>(find.text(l10n.learnHubReviewTitle(0)))
          .style
          ?.fontWeight,
      FontWeight.w600,
    );
  });

  testWidgets('refreshing counts pulses titles and keeps start tappable',
      (tester) async {
    final l10n = await pumpCards(
      tester,
      dueCount: 7,
      countsRefreshing: true,
    );

    expect(find.text(l10n.learnHubStartReview), findsOneWidget);
    expect(find.text(l10n.learnStartPracticeLearnedCards), findsOneWidget);
    expect(find.byType(HubInPlaceText), findsWidgets);

    final reviewStart =
        find.byKey(const ValueKey<String>('learn-hub-review-start'));
    final learnMini = find.byKey(const ValueKey<String>('learn-hub-learn'));
    final practiceMini =
        find.byKey(const ValueKey<String>('learn-hub-practice'));
    expect(tester.widget<InkWell>(reviewStart).onTap, isNotNull);
    expect(tester.widget<InkWell>(learnMini).onTap, isNotNull);
    expect(tester.widget<InkWell>(practiceMini).onTap, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('starting a lesson replaces the CTA with an in-place loader',
      (tester) async {
    final l10n = await pumpCards(
      tester,
      dueCount: 7,
      startingScenario: LessonScenario.reviewCards,
    );

    expect(find.text(l10n.learnHubStartReview), findsNothing);
    expect(
      find.byKey(const ValueKey<String>(HubInPlaceButtonLoader.keyName)),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester
          .widget<InkWell>(
            find.byKey(const ValueKey<String>('learn-hub-review-start')),
          )
          .onTap,
      isNull,
    );
  });

  testWidgets('one card: the main lesson on top, the other two in its band',
      (tester) async {
    await pumpCards(tester, dueCount: 7);
    final card = find.byType(LearnHubSessionCards);
    for (final key in [
      'learn-hub-review-start',
      'learn-hub-learn',
      'learn-hub-practice',
    ]) {
      expect(
        find.descendant(of: card, matching: find.byKey(ValueKey<String>(key))),
        findsOneWidget,
      );
    }
    final band = tester.getRect(find.byType(LearnHubTodayActions));
    expect(band.bottom, tester.getRect(card).bottom, reason: 'along its bottom');
    expect(tester.getRect(card).height, closeTo(LearnHubSessionCards.height, 1),
        reason: 'the skeleton has its size');
  });

  testWidgets('a new learner: Learn New alone, no Review or Practice',
      (tester) async {
    final l10n = await pumpCards(
      tester,
      dueCount: 0,
      started: false,
      practiceEligibleCount: 0,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-learn-start')),
      findsOneWidget,
    );
    expect(find.text(l10n.learnHubStartLearn), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('learn-hub-review')), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('learn-hub-practice')),
      findsNothing,
    );
    expect(find.byType(LearnHubTodayActions), findsNothing);
  });
}
