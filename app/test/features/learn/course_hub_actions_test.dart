import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Practice is half-width with a wrapping review title',
      (tester) async {
    var practiced = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            onPractice: () => practiced += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CourseHubActions));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.courseNextLesson), findsNothing);
    expect(find.text(l10n.coursePracticeSmallPrint), findsOneWidget);
    expect(l10n.coursePracticeSmallPrint, 'Review everything so far');

    final title = tester.widget<Text>(find.text(l10n.coursePracticeSmallPrint));
    expect(title.maxLines, 3);

    final card = tester.getRect(find.byKey(const ValueKey('course-practice')));
    final screenWidth = tester.getSize(find.byType(MaterialApp)).width;
    expect(card.height, closeTo(CourseHubActions.cardHeight, 1));
    expect(card.width, closeTo(screenWidth * CourseHubActions.widthFactor, 4));

    await tester.tap(find.byKey(const ValueKey('course-practice')));
    expect(practiced, 1);
  });

  testWidgets('Practice is disabled when onPractice is null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CourseHubActions(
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
