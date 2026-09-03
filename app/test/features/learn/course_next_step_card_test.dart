import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_next_step_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  bool articleRead = false,
  int lemmaCount = 40,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.adjectives',
    articleTitle: 'Nominative adjective agreement',
    articleDescription: 'Agree adjectives with nouns',
    cefr: 'A2',
    lemmaCount: lemmaCount,
    step: id,
    articleRead: articleRead,
  );
}

void main() {
  testWidgets('next-step card shows lesson title, progress, and continue',
      (tester) async {
    var continued = 0;
    final levels = buildCourseCefrLevels([
      _feature(id: 1, articleRead: true),
      _feature(id: 2),
      _feature(id: 3),
      _feature(id: 4),
    ]);
    final action = courseNextPathAction(levels)!;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseNextStepCard(
            action: action,
            onContinue: () => continued += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('Nominative adjective agreement'), findsOneWidget);
    expect(find.text(l10n.courseLessonBadge('A2', 2)), findsOneWidget);
    expect(find.text(l10n.courseLevelProgressLabel('A2')), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text(l10n.courseContinueLesson), findsOneWidget);

    final cardWidth = tester.getSize(find.byType(CourseNextStepCard)).width;
    const horizontalPad = 32.0;
    final contentWidth = cardWidth - horizontalPad;
    expect(
      tester.getSize(find.text('Nominative adjective agreement')).width,
      lessThanOrEqualTo(contentWidth * 0.7 + 1),
    );
    expect(
      tester.getSize(find.byType(LinearProgressIndicator)).width,
      closeTo(contentWidth * 2 / 3, 1),
    );

    await tester.tap(find.byKey(const ValueKey('course-next-step-continue')));
    expect(continued, 1);
  });

  testWidgets('complete path hides the continue button', (tester) async {
    final levels = buildCourseCefrLevels(
      [
        _feature(id: 1, articleRead: true),
        _feature(id: 2, articleRead: true),
      ],
      completedPracticeKeys: {'practice-A2-0'},
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseNextStepCard(
            action: courseNextPathAction(levels)!,
            onContinue: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.courseCompleteTitle), findsOneWidget);
    expect(find.text(l10n.courseContinueLesson), findsNothing);
    expect(
        find.byKey(const ValueKey('course-next-step-continue')), findsNothing);
  });
}
