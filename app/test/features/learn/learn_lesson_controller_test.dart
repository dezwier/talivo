import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';

void main() {
  group('LearnLessonController.waitForDbUpdate', () {
    test('returns immediately when no sync is in flight', () async {
      final controller = LearnLessonController();
      await controller.waitForDbUpdate().timeout(Duration.zero);
    });

    test('awaits the in-flight lesson sync future', () async {
      final controller = LearnLessonController();
      final delayed = Completer<void>();
      controller.setDbUpdateFuture(delayed.future);

      var completed = false;
      final wait = controller.waitForDbUpdate().then((_) => completed = true);

      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);

      delayed.complete();
      await wait;
      expect(completed, isTrue);
    });
  });
}
