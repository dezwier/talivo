import 'package:flutter/foundation.dart';

/// Simple notifier for lesson completion events.
/// Used to notify other parts of the app (like the profile calendar)
/// when a lesson is completed.
class LessonCompletionNotifier extends ChangeNotifier {
  /// Notify listeners that a lesson has been completed (a Learn or a Course lesson).
  /// This should be called after a lesson is successfully synced to the backend.
  void notifyLessonCompleted() {
    notifyListeners();
  }
}
