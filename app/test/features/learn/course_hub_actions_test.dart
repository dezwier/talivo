import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Practice is a full-width review-style card', (tester) async {
    var practiced = 0;
    var filtered = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            articleCount: 12,
            onPractice: () => practiced += 1,
            onFilter: () => filtered += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CourseHubActions));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.courseNextLesson), findsNothing);
    expect(find.text(l10n.coursePracticeSmallPrint), findsOneWidget);
    expect(find.text(l10n.coursePracticeStart), findsOneWidget);
    expect(find.text(l10n.coursePracticeArticleCount(12)), findsOneWidget);

    final card = tester.getSize(find.byType(CourseHubActions));
    final screenWidth = tester.getSize(find.byType(MaterialApp)).width;
    expect(card.height, closeTo(CourseHubActions.cardHeight, 1));
    expect(card.width, closeTo(screenWidth, 4));

    await tester.tap(find.byKey(const ValueKey('course-practice')));
    expect(practiced, 1);
    expect(filtered, 0);
  });

  testWidgets('Filter icon does not start practice', (tester) async {
    var practiced = 0;
    var filtered = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            articleCount: 3,
            onPractice: () => practiced += 1,
            onFilter: () => filtered += 1,
            filterActive: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('course-practice-filter')));
    expect(filtered, 1);
    expect(practiced, 0);
  });

  testWidgets('Practice is disabled when onPractice is null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CourseHubActions(
            articleCount: 0,
            onPractice: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final inkWell = tester.widget<InkWell>(
      find.byKey(const ValueKey('course-practice')),
    );
    expect(inkWell.onTap, isNull);
  });
}
