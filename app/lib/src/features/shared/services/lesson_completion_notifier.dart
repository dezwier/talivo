import 'package:flutter/foundation.dart';

/// Simple notifier for lesson completion events.
/// Used to notify other parts of the app (like the profile calendar) 
/// when a lesson is completed.
class LessonCompletionNotifier extends ChangeNotifier {
  static final LessonCompletionNotifier _instance = LessonCompletionNotifier._internal();
  factory LessonCompletionNotifier() => _instance;
  LessonCompletionNotifier._internal();

  /// Notify listeners that a lesson has been completed.
  /// This should be called after a lesson is successfully synced to the backend.
  void notifyLessonCompleted() {
    notifyListeners();
  }
}

