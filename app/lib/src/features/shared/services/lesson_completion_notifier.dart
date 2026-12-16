import 'package:flutter/foundation.dart';

/// Simple notifier for lesson completion events.
/// Used to notify other parts of the app (like the profile calendar)
/// when a lesson is completed.
class LessonCompletionNotifier extends ChangeNotifier {
  bool _lastFromCourse = false;

  /// The last lesson was theory cards answered on the Course tab (a card or a review), not a
  /// lesson of the Learn tab: Learn's cached workouts may still ask those cards.
  bool get lastFromCourse => _lastFromCourse;

  /// Notify listeners that a lesson has been completed.
  /// This should be called after a lesson is successfully synced to the backend.
  void notifyLessonCompleted({bool fromCourse = false}) {
    _lastFromCourse = fromCourse;
    notifyListeners();
  }
}
