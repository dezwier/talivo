import 'package:flutter/foundation.dart';

/// Told when the learner's Course progress was reset (Settings), so a Course tab that is already
/// showing a board loads it again at once.
class CourseResetSignal extends ChangeNotifier {
  CourseResetSignal._();

  static final CourseResetSignal instance = CourseResetSignal._();

  /// For tests that need a signal of their own.
  @visibleForTesting
  factory CourseResetSignal.forTest() = CourseResetSignal._;

  int? userId;
  String? nativeLanguage;
  String? learningLanguage;

  /// [userId]'s Course of [nativeLanguage]-[learningLanguage] was reset; listeners read the
  /// fields to see whose.
  void fire({int? userId, String? nativeLanguage, String? learningLanguage}) {
    this.userId = userId;
    this.nativeLanguage = nativeLanguage;
    this.learningLanguage = learningLanguage;
    notifyListeners();
  }
}
