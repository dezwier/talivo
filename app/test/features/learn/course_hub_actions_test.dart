import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Learn shows Next lesson and the article name, Practice subtitle',
      (tester) async {
    var learned = 0;
    var practiced = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseHubActions(
            nextLessonSubtitle: 'Definite articles',
            onLearn: () => learned += 1,
            onPractice: () => practiced += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(CourseHubActions));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.courseNextLesson), findsOneWidget);
    expect(find.text('Definite articles'), findsOneWidget);
    expect(find.text(l10n.coursePracticeSmallPrint), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+$')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('course-learn')));
    await tester.tap(find.byKey(const ValueKey('course-practice')));
    expect(learned, 1);
    expect(practiced, 1);
  });

  testWidgets('Learn is disabled when onLearn is null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CourseHubActions(
            nextLessonSubtitle: '',
            onLearn: null,
            onPractice: null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final learnButton = tester.widget<ElevatedButton>(
      find.descendant(
        of: find.byKey(const ValueKey('course-learn')),
        matching: find.byType(ElevatedButton),
      ),
    );
    expect(learnButton.onPressed, isNull);
  });
}
