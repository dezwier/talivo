import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  Future<AppLocalizations> pumpCards(
    WidgetTester tester, {
    required int dueCount,
    int newAvailableCount = 4,
    bool countsRefreshing = false,
    LessonScenario? startingScenario,
  }) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: LearnHubSessionCards(
              dueCount: dueCount,
              newAvailableCount: newAvailableCount,
              practiceEligibleCount: 2,
              masteredFraction: 0.25,
              canStart: true,
              countsRefreshing: countsRefreshing,
              startingScenario: startingScenario,
              onReview: () {},
              onLearn: () {},
              onPractice: () {},
            ),
          ),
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
      FontWeight.w500,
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
      FontWeight.w500,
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
}
