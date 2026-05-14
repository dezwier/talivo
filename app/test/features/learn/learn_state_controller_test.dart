import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_state_controller.dart';

/// Pre-split regression coverage for LearnStateController.
///
/// LearnStateController is owned by LearnController (which is on Phase 9's
/// split list). This test pins down its public state machine so the planned
/// file split cannot change observable behavior.
void main() {
  group('LearnStateController defaults', () {
    test('starts in loading state with empty data and "learned" card mode', () {
      final c = LearnStateController();
      expect(c.isLoading, isTrue);
      expect(c.isRefreshing, isFalse);
      expect(c.errorMessage, isNull);
      expect(c.concepts, isEmpty);
      expect(c.exercises, isEmpty);
      expect(c.cardsToLearn, 10);
      expect(c.cardMode, 'learned');
      expect(c.includeNewCards, isFalse);
      expect(c.includeLearnedCards, isTrue);
      expect(c.isLessonActive, isFalse);
      expect(c.currentLessonIndex, 0);
      expect(c.activeLessonScenario, LessonScenario.reviewCards);
    });
  });

  group('LearnStateController setters', () {
    test('idempotent setLoading does not notify listeners on no-op', () {
      final c = LearnStateController();
      var notified = 0;
      c.addListener(() => notified++);

      c.setLoading(true); // already true
      expect(notified, 0);

      c.setLoading(false);
      expect(notified, 1);
      expect(c.isLoading, isFalse);
    });

    test('setCardMode updates includeNewCards / includeLearnedCards', () {
      final c = LearnStateController();
      c.setCardMode('new');
      expect(c.includeNewCards, isTrue);
      expect(c.includeLearnedCards, isFalse);

      c.setCardMode('learned');
      expect(c.includeNewCards, isFalse);
      expect(c.includeLearnedCards, isTrue);

      c.setCardMode('practice');
      expect(c.includeLearnedCards, isTrue);

      c.setCardMode('auto');
      expect(c.includeNewCards, isFalse);
      expect(c.includeLearnedCards, isFalse);
    });

    test('setCardsToLearn rejects non-positive values', () {
      final c = LearnStateController();
      c.setCardsToLearn(20);
      expect(c.cardsToLearn, 20);

      c.setCardsToLearn(0);
      expect(c.cardsToLearn, 20);

      c.setCardsToLearn(-5);
      expect(c.cardsToLearn, 20);
    });

    test('setCounts batches changes and only notifies once', () {
      final c = LearnStateController();
      var notified = 0;
      c.addListener(() => notified++);

      c.setCounts(
        totalConceptsCount: 10,
        filteredConceptsCount: 7,
        conceptsWithBothLanguagesCount: 6,
        conceptsWithoutCardsCount: 2,
        dueCardsCount: 4,
      );
      expect(notified, 1);
      expect(c.totalConceptsCount, 10);
      expect(c.filteredConceptsCount, 7);
      expect(c.conceptsWithBothLanguagesCount, 6);
      expect(c.conceptsWithoutCardsCount, 2);
      expect(c.dueCardsCount, 4);

      // No-op repeated call must not notify.
      c.setCounts(totalConceptsCount: 10, dueCardsCount: 4);
      expect(notified, 1);
    });
  });

  group('LearnStateController lesson lifecycle', () {
    test('resetLessonState turns off lesson and clears index/report', () {
      final c = LearnStateController();
      c.setLessonActive(true);
      c.setCurrentLessonIndex(5);
      c.setShowReportCard(true);

      c.resetLessonState();

      expect(c.isLessonActive, isFalse);
      expect(c.currentLessonIndex, 0);
      expect(c.showReportCard, isFalse);
    });

    test('clearConceptsAndExercises empties both lists', () {
      final c = LearnStateController();
      c.setConcepts(const [
        {'id': 1},
      ]);
      c.setExercises(const []); // already empty list still notifies (intentional)
      c.clearConceptsAndExercises();
      expect(c.concepts, isEmpty);
      expect(c.exercises, isEmpty);
    });
  });
}
