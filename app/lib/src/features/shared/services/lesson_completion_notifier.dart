import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/learn/data/lesson_service.dart';

/// Tells other parts of the app (like the profile calendar) that the API has lessons it did not
/// have before, whoever sent them: it follows [LessonService.sentCount].
class LessonCompletionNotifier extends ChangeNotifier {
  LessonCompletionNotifier() {
    _sentCount.addListener(notifyLessonCompleted);
  }

  final _sentCount = LessonService.sentCount;

  /// Notify listeners that a lesson has been completed (a Words, Rules or Symbols lesson).
  void notifyLessonCompleted() {
    notifyListeners();
  }

  @override
  void dispose() {
    _sentCount.removeListener(notifyLessonCompleted);
    super.dispose();
  }
}
