import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import '../../../support/pump_app.dart';

CourseStep _step(
  int id, {
  bool hasCard = true,
  bool inDeck = false,
  int bin = 0,
  bool due = false,
  bool graduated = false,
  String title = '',
}) =>
    CourseStep(
      id: id,
      name: 'morphology.article.point_$id',
      category: 'morphology',
      cefr: 'A1',
      step: id,
      title: title.isEmpty ? 'Card $id' : title,
      hasCard: hasCard,
      inDeck: inDeck,
      leitnerBin: bin,
      due: due,
      graduated: graduated,
    );

Future<void> _pump(
  WidgetTester tester,
  List<CourseStep> steps, {
  int? hereStepId,
  ValueChanged<CourseStep>? onOpen,
}) async {
  await pumpLocalizedApp(
    tester,
    AppSnackbarHost(
      child: SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: CourseGooseBoard(
            steps: steps,
            cefr: 'A1',
            hereStepId: hereStepId,
            onOpen: onOpen ?? (_) {},
          ),
        ),
      ),
    ),
    size: const Size(400, 1400),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('step states follow the board flags', () {
    expect(courseStepState(_step(1, hasCard: false)), CourseStepState.comingSoon);
    expect(courseStepState(_step(1)), CourseStepState.fresh);
    expect(courseStepState(_step(1, inDeck: true, bin: 2)), CourseStepState.inDeck);
    expect(courseStepState(_step(1, inDeck: true, bin: 2, due: true)), CourseStepState.due);
    expect(courseStepState(_step(1, inDeck: true, graduated: true)), CourseStepState.graduated);
    expect(courseStepState(_step(1, inDeck: true, bin: 8, graduated: true, due: true)), CourseStepState.due,
        reason: 'the server keeps graduated cards due for review');
  });

  test('a graduated card that is due counts as due', () {
    const board = CourseBoard(
      nativeLanguage: 'en',
      learningLanguage: 'it',
      hasGeneration: true,
      steps: [
        CourseStep(id: 1, cefr: 'A1', step: 1, hasCard: true, inDeck: true, leitnerBin: 8, graduated: true, due: true),
        CourseStep(id: 2, cefr: 'A1', step: 2, hasCard: true, inDeck: true, leitnerBin: 8, graduated: true),
      ],
    );
    expect(CourseLessonCounts.of(courseBoardLevels(board)).dueCount, 1);
    expect(courseBoardLevels(board).single.isComplete, isTrue);
  });

  test('levels group squares by CEFR in course order; next square and due count', () {
    const board = CourseBoard(
      nativeLanguage: 'en',
      learningLanguage: 'it',
      hasGeneration: true,
      steps: [
        CourseStep(id: 9, cefr: 'A2', step: 1, hasCard: true),
        CourseStep(id: 2, cefr: 'A1', step: 2, hasCard: true, inDeck: true, due: true),
        CourseStep(id: 1, cefr: 'a1', step: 1, hasCard: true, inDeck: true),
        CourseStep(id: 3, cefr: 'A1', step: 3, hasCard: false),
      ],
    );
    final levels = courseBoardLevels(board);
    expect([for (final level in levels) level.cefr], ['A1', 'A2']);
    expect([for (final step in levels.first.steps) step.id], [1, 2, 3]);
    expect(courseNextStep(levels)?.id, 9);
    expect(courseCurrentLevel(levels), 'A2');
    expect(CourseLessonCounts.of(courseBoardLevels(board)).dueCount, 1);
  });

  testWidgets('each state draws its own token', (tester) async {
    await _pump(
      tester,
      [
        _step(1, inDeck: true, bin: 3),
        _step(2, inDeck: true, bin: 1, due: true),
        _step(3, inDeck: true, graduated: true),
        _step(4),
        _step(5, hasCard: false),
      ],
      hereStepId: 4,
    );

    expect(find.byKey(ValueKey(CourseGooseStep.binKey(1))), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(2))), findsOneWidget);
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(1))), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(ValueKey(CourseGooseStep.stepKey(3))),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
    // The next card has the "Next card" chip.
    expect(find.byKey(const ValueKey(CourseGooseStep.continueKey)), findsOneWidget);
    expect(find.text('NEXT CARD'), findsOneWidget);
    expect(find.text('Card 5'), findsOneWidget);
  });

  testWidgets('a card not made yet says it is coming soon and does not open', (tester) async {
    final opened = <int>[];
    await _pump(tester, [_step(1), _step(2, hasCard: false)], onOpen: (step) => opened.add(step.id));

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(2))));
    await tester.pump();
    expect(opened, isEmpty);
    expect(find.text('This card is coming soon.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('tapping a square with a card, or its title, opens it', (tester) async {
    final opened = <int>[];
    await _pump(tester, [_step(1, inDeck: true, bin: 1), _step(2)], onOpen: (step) => opened.add(step.id));

    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(1))));
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.labelKey(2))));
    await tester.pump();
    expect(opened, [1, 2]);
  });
}
