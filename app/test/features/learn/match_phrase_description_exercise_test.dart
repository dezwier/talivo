import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/selectable_concept_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_phrase_description_exercise_widget.dart';

import '../../support/exercise_fixtures.dart';
import '../../support/pump_app.dart';

/// Characterization tests for the match-phrase-description exercise.
///
/// The six match variants share up to 0.84 pairwise similarity and had no test
/// coverage at all, which is why unifying them stayed deferred. These pin the
/// behaviour any unified `MatchExerciseWidget` must reproduce, in particular
/// the retry semantics: a wrong answer reports nothing and lets the learner try
/// again, and only the eventual correct answer reports an outcome.
void main() {
  final target = conceptFixture(
    id: 1,
    learningTerm: 'la casa',
    description: 'the building where you live',
    nativeTerm: 'the house',
  );
  final distractor = conceptFixture(
    id: 2,
    learningTerm: 'el coche',
    description: 'the vehicle you drive',
    nativeTerm: 'the car',
  );

  // The widget waits 1000ms after a correct answer and 1500ms after a wrong one.
  const feedbackWindow = Duration(milliseconds: 1600);

  Future<_Recorded> pumpExercise(
    WidgetTester tester, {
    required List<Map<String, dynamic>> options,
  }) async {
    final recorded = _Recorded();
    await pumpLocalizedApp(
      tester,
      MatchPhraseDescriptionExerciseWidget(
        exercise: matchExerciseFixture(
          type: ExerciseType.matchPhraseDescription,
          target: target,
          options: options,
        ),
        onComplete: () => recorded.completed = true,
        onExerciseStart: (exercise) => recorded.started = exercise,
        onExerciseComplete: (exercise, outcome, {hintCount, failureReason}) {
          recorded.outcomes.add(outcome);
          recorded.failureReasons.add(failureReason);
        },
      ),
      providers: conceptCardProviders(),
    );
    await tester.pump();
    return recorded;
  }

  Finder cardAt(int index) =>
      find.byType(SelectableConceptCardWidget).at(index);

  testWidgets('renders one selectable card per concept that has a description',
      (tester) async {
    await pumpExercise(tester, options: [target, distractor]);

    expect(find.byType(SelectableConceptCardWidget), findsNWidgets(2));
    // Descriptions render sentence-cased through Text.rich.
    expect(findRichText('The building where you live'), findsOneWidget);
    expect(findRichText('The vehicle you drive'), findsOneWidget);
  });

  testWidgets('drops concepts that have no description', (tester) async {
    final noDescription = conceptFixture(id: 3, learningTerm: 'el perro');
    await pumpExercise(tester, options: [target, noDescription]);

    expect(find.byType(SelectableConceptCardWidget), findsOneWidget);
  });

  testWidgets('reports the exercise start once on first build', (tester) async {
    final recorded = await pumpExercise(tester, options: [target, distractor]);

    expect(recorded.started, isNotNull);
    expect(recorded.started!.id, 'ex-1');
  });

  testWidgets('a correct first answer succeeds, then completes after the delay',
      (tester) async {
    final recorded = await pumpExercise(tester, options: [target, distractor]);

    await tester.tap(cardAt(0));
    await tester.pump();

    expect(recorded.outcomes, [ExerciseOutcome.succeeded]);
    expect(recorded.failureReasons, [null]);
    expect(recorded.completed, isFalse);

    await tester.pump(feedbackWindow);
    expect(recorded.completed, isTrue);
  });

  testWidgets('a wrong answer reports nothing and stays on the card',
      (tester) async {
    final recorded = await pumpExercise(tester, options: [target, distractor]);

    await tester.tap(cardAt(1));
    await tester.pump();

    expect(recorded.outcomes, isEmpty);
    expect(recorded.completed, isFalse);

    // Feedback clears and the exercise remains answerable.
    await tester.pump(feedbackWindow);
    expect(recorded.completed, isFalse);
    expect(find.byType(SelectableConceptCardWidget), findsNWidgets(2));
  });

  testWidgets('taps are ignored while wrong-answer feedback is showing',
      (tester) async {
    final recorded = await pumpExercise(tester, options: [target, distractor]);

    await tester.tap(cardAt(1));
    await tester.pump();
    await tester.tap(cardAt(0));
    await tester.pump();

    expect(recorded.outcomes, isEmpty);

    await tester.pump(feedbackWindow);
  });

  testWidgets('recovering after a wrong answer reports failed', (tester) async {
    final recorded = await pumpExercise(tester, options: [target, distractor]);

    await tester.tap(cardAt(1));
    await tester.pump(feedbackWindow);

    await tester.tap(cardAt(0));
    await tester.pump();

    expect(recorded.outcomes, [ExerciseOutcome.failed]);
    expect(recorded.failureReasons, ['Wrong answer selected first']);

    await tester.pump(feedbackWindow);
    expect(recorded.completed, isTrue);
  });

  testWidgets('offers a skip affordance when no concept has a description',
      (tester) async {
    final recorded = await pumpExercise(
      tester,
      options: [conceptFixture(id: 4, learningTerm: 'el gato')],
    );

    expect(find.byType(SelectableConceptCardWidget), findsNothing);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(recorded.completed, isTrue);
  });
}

class _Recorded {
  Exercise? started;
  bool completed = false;
  final List<ExerciseOutcome> outcomes = <ExerciseOutcome>[];
  final List<String?> failureReasons = <String?>[];
}
