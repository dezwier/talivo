import 'dart:async';

import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Gets a lesson's results to the API without losing them on the way: they are written to the
/// device after every answer and sent from there, again until the API has them
/// ([LessonOutboxStore], [LessonService.sendPending]). Nothing here throws: storage or network
/// trouble must never reach the lesson.
class LessonResultsHelper {
  LessonResultsHelper(this._auth, this._lessons, this._cardMode, {String? Function()? nativeLanguage})
      : _nativeLanguage = nativeLanguage ?? (() => null) {
    _lessons.onCleared = (lessonId) => _quietly(LessonOutboxStore.clearDraft(lessonId));
  }

  final AuthProvider _auth;
  final LearnLessonController _lessons;

  /// The running lesson's kind: 'new', 'learned' or 'practice'.
  final String Function() _cardMode;

  /// The lesson's native language, sent with theory answers (their cards are of that pair).
  final String? Function() _nativeLanguage;

  static void _quietly(Future<void> write) => unawaited(write.catchError((Object _) {}));

  /// The current lesson's results as the outbox keeps them; null when there is nothing to send.
  PendingLesson? _current() {
    final user = _auth.currentUser;
    final lessonId = _lessons.lessonId;
    if (user == null || lessonId == null) return null;
    final exercises = LessonService.exercisesPayload(_lessons.exercisePerformances);
    final theory = [for (final answer in _lessons.theoryAnswers) answer.toJson()];
    final symbols = [for (final answer in _lessons.symbolAnswers) answer.toJson()];
    if (exercises.isEmpty && theory.isEmpty && symbols.isEmpty) return null;
    return PendingLesson(
      id: lessonId,
      userId: user.id,
      kind: _cardMode(),
      exercises: exercises,
      theoryExercises: theory,
      symbolExercises: symbols,
      // Word-only lessons are sent exactly as before.
      nativeLanguage: theory.isEmpty && symbols.isEmpty ? null : _nativeLanguage(),
      savedAt: DateTime.now(),
    );
  }

  /// After every answer: a lesson survives the app being closed half-way. True when the lesson
  /// has something to send.
  bool saveDraft() {
    final results = _current();
    if (results == null) return false;
    _quietly(LessonOutboxStore.saveDraft(results));
    return true;
  }

  /// The user left the lesson without ending it (another language, another card's lesson, signed
  /// out): what was answered goes to the outbox and is sent, now or at the next sign-in. Call
  /// before the performances are cleared.
  void keepAnswers() {
    final lessonId = _lessons.lessonId;
    if (lessonId == null) return;
    _quietly(LessonOutboxStore.adoptDraft(id: lessonId).then((_) async {
      final user = _auth.currentUser;
      if (user != null) await LessonService.sendPending(user.id);
    }));
  }

  /// The lesson is finished or saved: to the outbox, then to the API. True when the API has it;
  /// false when it waits in the outbox for [sendSaved].
  Future<bool> record() async {
    final results = _current();
    if (results == null) return false;
    try {
      return await LessonService.record(results);
    } catch (_) {
      return false;
    }
  }

  /// Sends lessons the API does not have yet: one whose save failed, or one the app was closed
  /// in the middle of. True when the API took any.
  Future<bool> sendSaved() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      // A draft of no lesson running now was left by an earlier run of the app.
      await LessonOutboxStore.adoptDraft(exceptId: _lessons.lessonId);
      return await LessonService.sendPending(user.id) > 0;
    } catch (_) {
      return false;
    }
  }
}
