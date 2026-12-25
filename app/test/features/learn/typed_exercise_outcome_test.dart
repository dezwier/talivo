import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_free_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/scaffold_from_image_exercise_widget.dart';

import '../../support/exercise_fixtures.dart';
import '../../support/pump_app.dart';

/// An answer's outcome is reported when it is given, a wrong one too: Previous
/// before Next (or before the phrase is complete) must not lose it.
void main() {
  testWidgets('a wrong typed answer is reported at once; Mark as correct again',
      (tester) async {
    final outcomes = <ExerciseOutcome>[];
    var completed = false;
    await pumpLocalizedApp(
      tester,
      ClozeFreeExerciseWidget(
        exercise: Exercise(
          id: 'cloze-1',
          type: ExerciseType.closeFreeExercise,
          concept: conceptFixture(
            id: 1,
            learningTerm: 'la casa',
            imagePath: 'https://example.test/casa.png',
          ),
        ),
        onComplete: () => completed = true,
        onExerciseComplete: (exercise, outcome, {hintCount, failureReason}) =>
            outcomes.add(outcome),
      ),
      size: const Size(800, 1600),
      providers: conceptCardProviders(),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'el coche');
    await tester.pump();
    await tester.tap(find.text('Enter'));
    await tester.pump();

    expect(outcomes, [ExerciseOutcome.failed]);
    expect(completed, isFalse);

    await tester.tap(find.text('Mark as correct'));
    await tester.pump();
    expect(outcomes, [ExerciseOutcome.failed, ExerciseOutcome.succeeded]);

    // Let the wait for the lemma audio run out.
    await tester.pump(const Duration(seconds: 6));
  });
  testWidgets('a wrong word in the scaffold is reported at once, and only once',
      (tester) async {
    final outcomes = <ExerciseOutcome>[];
    var completed = false;
    var answered = false;
    await pumpLocalizedApp(
      tester,
      ScaffoldFromImageExerciseWidget(
        exercise: Exercise(
          id: 'scaffold-1',
          type: ExerciseType.scaffoldFromImage,
          concept: conceptFixture(
            id: 1,
            learningTerm: 'la casa',
            imagePath: 'https://example.test/casa.png',
          ),
        ),
        onComplete: () => completed = true,
        onAnswered: () => answered = true,
        onExerciseComplete: (exercise, outcome, {hintCount, failureReason}) =>
            outcomes.add(outcome),
      ),
      size: const Size(800, 1600),
      providers: conceptCardProviders(),
    );
    await tester.pump();

    await tester.tap(find.text('casa'));
    await tester.pump();
    expect(outcomes, [ExerciseOutcome.failed]);

    // Put back and done right: nothing more is reported.
    await tester.tap(find.text('casa'));
    await tester.pump();
    await tester.tap(find.text('la'));
    await tester.pump();
    await tester.tap(find.text('casa'));
    await tester.pump();
    expect(outcomes, [ExerciseOutcome.failed]);

    // Built: the lesson may offer Continue at once; nothing moves on by itself.
    expect(answered, isTrue);
    await tester.pump(const Duration(seconds: 6));
    expect(completed, isFalse);
  });
}
