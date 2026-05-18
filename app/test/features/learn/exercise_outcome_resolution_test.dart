import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolveClozeExerciseOutcome', () {
    test('hint-only completion counts as neededHints', () {
      expect(
        resolveClozeExerciseOutcome(
          markAsCorrectOverride: false,
          wasSkipped: false,
          hasRedLetters: false,
          hintUsed: true,
        ),
        ExerciseOutcome.neededHints,
      );
    });

    test('wrong answer counts as failed even when hints were used', () {
      expect(
        resolveClozeExerciseOutcome(
          markAsCorrectOverride: false,
          wasSkipped: false,
          hasRedLetters: true,
          hintUsed: true,
        ),
        ExerciseOutcome.failed,
      );
    });

    test('mark as correct override counts as succeeded', () {
      expect(
        resolveClozeExerciseOutcome(
          markAsCorrectOverride: true,
          wasSkipped: false,
          hasRedLetters: true,
          hintUsed: true,
        ),
        ExerciseOutcome.succeeded,
      );
    });

    test('clean success stays succeeded', () {
      expect(
        resolveClozeExerciseOutcome(
          markAsCorrectOverride: false,
          wasSkipped: false,
          hasRedLetters: false,
          hintUsed: false,
        ),
        ExerciseOutcome.succeeded,
      );
    });
  });

  group('isClozeEffectiveFailureAttempt', () {
    test('hint-only attempt is not a UI failure', () {
      expect(
        isClozeEffectiveFailureAttempt(
          markAsCorrectOverride: false,
          wasSkipped: false,
          hasRedLetters: false,
        ),
        isFalse,
      );
    });
  });
}
