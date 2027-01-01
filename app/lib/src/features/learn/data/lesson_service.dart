import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/shared/data/answer_streak.dart';
import 'package:archipelago/src/features/shared/data/language_change_store.dart';

/// What happened to a lesson the app tried to send. [failed]: the API broke on this one, which waits;
/// [later]: no lesson gets through now.
enum _Sent { taken, refused, failed, later }

/// Lesson completion: a lesson's results go to the outbox on the device first and from there
/// to the API, again and again until it has them (see [LessonOutboxStore]).
class LessonService {
  /// Sends one lesson; throws when the API did not take it. Replaced in tests.
  static Future<void> Function(PendingLesson lesson) send = _post;

  /// A waiting lesson holds up fetching for this long: one the API goes on failing on would
  /// otherwise do so until the outbox gives it up. The API ignores a repeated answer on a card.
  static const outboxHoldsUpFor = Duration(hours: 24);

  /// How many lessons the API took in this run of the app. It changes, and tells its listeners,
  /// once for each run through the outbox that sent any, whoever asked for it.
  static ValueNotifier<int> sentCount = ValueNotifier(0);

  static Future<int>? _flushing;

  /// Who asked for another pass while one ran.
  static int? _again;

  /// The app's own id for a new lesson.
  static String newLessonId() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// The `exercises` of the request: discovery and summary cards and anything without a
  /// lemma and script are left out (progress is per lemma script).
  static List<Map<String, dynamic>> exercisesPayload(List<ExercisePerformance> performances) => [
        for (final p in performances)
          if (p.exerciseType != ExerciseType.discovery &&
              p.exerciseType != ExerciseType.summary &&
              !p.exerciseType.isTheory &&
              !p.exerciseType.isSymbol &&
              p.learningLemmaId != null &&
              p.learningScriptId != null)
            {
              'lemma_id': p.learningLemmaId,
              'script_id': p.learningScriptId,
              'exercise_type': p.exerciseType.apiValue,
              'result': switch (p.outcome) {
                ExerciseOutcome.succeeded => 'success',
                ExerciseOutcome.neededHints => 'hint',
                ExerciseOutcome.failed => 'fail',
              },
              'start_time': p.startTime.toUtc().toIso8601String(),
              'end_time': p.endTime.toUtc().toIso8601String(),
            },
      ];

  /// Keeps [lesson] on the device and sends what is waiting. True when the API has this lesson
  /// now; false when it stays in the outbox for [sendPending] to try again.
  static Future<bool> record(PendingLesson lesson) async {
    await LessonOutboxStore.put(lesson);
    AnswerStreak.commit();
    await sendPending(lesson.userId);
    final waiting = await LessonOutboxStore.pending();
    return !waiting.any((other) => other.id == lesson.id);
  }

  /// Sends [userId]'s waiting lessons, oldest first; how many the API took. One run at a time: a
  /// call while one runs waits for it, and the run then goes through the outbox once more, since
  /// it read the outbox before the caller's lesson was put in it. A change of languages being sent
  /// goes first.
  static Future<int> sendPending(int userId) {
    final running = _flushing;
    if (running != null) {
      _again = userId;
      return running;
    }
    return _flushing = _flush(userId).whenComplete(() => _flushing = null).then((taken) {
      sentCount.value += taken;
      return taken;
    });
  }

  /// Sends what waits of [userId]'s lessons; true when none saved in the last [outboxHoldsUpFor]
  /// is left. Until then nothing about lessons is fetched: the API would answer with the state
  /// from before that lesson. Nor while a change of languages waits ([LanguageChangeStore]): the
  /// account has another pair. Never throws.
  static Future<bool> mayFetch(int userId) async {
    try {
      await sendPending(userId);
      if (await LanguageChangeStore.waiting(userId)) return false;
      final waiting = await LessonOutboxStore.pending();
      final since = DateTime.now().subtract(outboxHoldsUpFor);
      return !waiting.any((lesson) => lesson.userId == userId && lesson.savedAt.isAfter(since));
    } catch (_) {
      return false;
    }
  }

  /// For the next test: nobody listens, and a run a finished test left behind holds up nothing.
  @visibleForTesting
  static void debugReset() {
    sentCount = ValueNotifier(0);
    _flushing = null;
    _again = null;
  }

  static Future<int> _flush(int userId) async {
    var taken = 0;
    int? next = userId;
    while (next != null) {
      _again = null;
      taken += await _sendPending(next);
      next = _again;
    }
    return taken;
  }

  static Future<int> _sendPending(int userId) async {
    if (LanguageChangeStore.sending case final change?) await change;
    var taken = 0;
    for (final lesson in await LessonOutboxStore.pending()) {
      if (lesson.userId != userId) continue;
      final sent = lesson.exercises.isEmpty && lesson.theoryExercises.isEmpty && lesson.symbolExercises.isEmpty
          ? _Sent.refused : await _trySend(lesson);
      if (sent == _Sent.later) break; // no connection: the rest waits too
      if (sent == _Sent.failed) continue;
      await LessonOutboxStore.remove(lesson.id);
      if (sent == _Sent.taken) taken++;
    }
    return taken;
  }

  static Future<_Sent> _trySend(PendingLesson lesson) async {
    try {
      await send(lesson);
      return _Sent.taken;
    } on HttpException catch (e) {
      // A request the API will never take is not sent again; a sign-in, a time-out, a limit
      // or a server error is.
      final status = e.statusCode ?? 0;
      if (status >= 500) return _Sent.failed;
      final refused = status >= 400 && status < 500 && !const {401, 408, 429}.contains(status);
      return refused ? _Sent.refused : _Sent.later;
    } catch (_) {
      return _Sent.later;
    }
  }

  /// The body of `POST /lessons/complete`. A word-only lesson without a native language
  /// sends what it always did.
  static Map<String, dynamic> requestBody(PendingLesson lesson) => {
        'user_id': lesson.userId,
        'kind': lesson.kind,
        'client_lesson_id': lesson.id,
        'exercises': lesson.exercises,
        'user_lemmas': const <Object>[], // the API works progress out from the exercises
        if (lesson.theoryExercises.isNotEmpty) 'theory_exercises': lesson.theoryExercises,
        if (lesson.symbolExercises.isNotEmpty) 'symbol_exercises': lesson.symbolExercises,
        if (lesson.nativeLanguage != null) 'native_language': lesson.nativeLanguage,
      };

  static Future<void> _post(PendingLesson lesson) => ApiClient().post('/lessons/complete', body: requestBody(lesson));
}
