import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserCardsDataRefreshNotifier', () {
    test('increments generation and notifies listeners', () {
      final notifier = UserCardsDataRefreshNotifier();
      final initialGeneration = notifier.generation;
      var notifyCount = 0;
      notifier.addListener(() => notifyCount++);

      notifier.request();
      notifier.request();

      expect(notifier.generation, initialGeneration + 2);
      expect(notifyCount, 2);
    });
  });

  group('LessonCompletionNotifier', () {
    test('notifies listeners on completion event', () {
      final notifier = LessonCompletionNotifier();
      var notifyCount = 0;
      notifier.addListener(() => notifyCount++);

      notifier.notifyLessonCompleted();

      expect(notifyCount, 1);
      expect(notifier.lastFromCourse, isFalse);
    });

    test('says when the lesson was Course answers', () {
      final notifier = LessonCompletionNotifier();
      notifier.notifyLessonCompleted(fromCourse: true);
      expect(notifier.lastFromCourse, isTrue);
      notifier.notifyLessonCompleted();
      expect(notifier.lastFromCourse, isFalse);
    });
  });
}
