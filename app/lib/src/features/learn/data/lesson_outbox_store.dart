import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';

/// Lesson results on the device that the API does not have yet.
///
/// - The drafts: the lessons being done (a Learn lesson and a Course lesson may run at once),
///   each rewritten after every exercise, so a lesson survives the app being closed half-way.
/// - The outbox: finished (or saved) lessons, kept until the API has taken them.
class LessonOutboxStore {
  static const _outboxKey = 'lesson_outbox_v1';
  /// A list of drafts (an earlier build wrote one draft, not a list: still read).
  static const _draftKey = 'lesson_draft_v1';

  /// The lessons with a draft that run in this run of the app: theirs is not left over.
  static final Set<String> _running = {};

  /// A lesson nobody could send for this long is given up.
  static const maxAge = Duration(days: 30);

  // One write at a time: each one reads the list, changes it and writes it back.
  static Future<void> _queue = Future<void>.value();

  static Future<T> _serial<T>(Future<T> Function(SharedPreferences prefs) action) {
    final result = _queue.then((_) async => action(await SharedPreferences.getInstance()));
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static List<PendingLesson> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_outboxKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final oldest = DateTime.now().subtract(maxAge);
      return [
        for (final item in jsonDecode(raw) as List)
          if (PendingLesson.fromJson(item) case final lesson? when lesson.savedAt.isAfter(oldest)) lesson,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(SharedPreferences prefs, List<PendingLesson> lessons) => lessons.isEmpty
      ? prefs.remove(_outboxKey)
      : prefs.setString(_outboxKey, jsonEncode([for (final lesson in lessons) lesson.toJson()]));

  static List<PendingLesson> _readDrafts(SharedPreferences prefs) {
    final raw = prefs.getString(_draftKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      return [
        for (final item in decoded is List ? decoded : [decoded])
          if (PendingLesson.fromJson(item) case final lesson?) lesson,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _writeDrafts(SharedPreferences prefs, List<PendingLesson> drafts) => drafts.isEmpty
      ? prefs.remove(_draftKey)
      : prefs.setString(_draftKey, jsonEncode([for (final draft in drafts) draft.toJson()]));

  /// Drops the draft of lesson [id], if there is one.
  static Future<void> _dropDraft(SharedPreferences prefs, String id) async {
    _running.remove(id);
    final drafts = _readDrafts(prefs);
    final kept = [for (final draft in drafts) if (draft.id != id) draft];
    if (kept.length != drafts.length) await _writeDrafts(prefs, kept);
  }

  /// The lessons waiting to be sent, oldest first.
  static Future<List<PendingLesson>> pending() => _serial((prefs) async => _read(prefs));

  /// Puts [lesson] in the outbox (in place of one with the same id) and drops its draft.
  static Future<void> put(PendingLesson lesson) => _serial((prefs) async {
        final lessons = _read(prefs)..removeWhere((other) => other.id == lesson.id);
        await _write(prefs, [...lessons, lesson]);
        await _dropDraft(prefs, lesson.id);
      });

  /// The API has [id], or will never take it.
  static Future<void> remove(String id) => _serial((prefs) async {
        final lessons = _read(prefs);
        final kept = [for (final lesson in lessons) if (lesson.id != id) lesson];
        if (kept.length != lessons.length) await _write(prefs, kept);
      });

  /// The lesson being done, as far as it got (in place of its earlier draft; other lessons'
  /// drafts stay).
  static Future<void> saveDraft(PendingLesson lesson) => _serial((prefs) async {
        _running.add(lesson.id);
        final drafts = _readDrafts(prefs)..removeWhere((other) => other.id == lesson.id);
        await _writeDrafts(prefs, [...drafts, lesson]);
      });

  /// The lesson [id] was left without saving.
  static Future<void> clearDraft(String id) => _serial((prefs) => _dropDraft(prefs, id));

  /// Drafts go to the outbox, so what was answered counts: with [id], that lesson's (it was left
  /// without ending); without, every draft left by an earlier run of the app (it was closed
  /// during a lesson), not those of lessons running now, nor [exceptId]'s.
  static Future<void> adoptDraft({String? id, String? exceptId}) => _serial((prefs) async {
        final adopted = [
          for (final draft in _readDrafts(prefs))
            if (id != null ? draft.id == id : draft.id != exceptId && !_running.contains(draft.id)) draft,
        ];
        if (adopted.isEmpty) return;
        final ids = {for (final draft in adopted) draft.id};
        final lessons = _read(prefs)..removeWhere((other) => ids.contains(other.id));
        await _write(prefs, [...lessons, ...adopted]);
        for (final draft in adopted) {
          await _dropDraft(prefs, draft.id);
        }
      });

  /// [lesson] without its theory answers on [cardIds]; null when nothing is left of it.
  static PendingLesson? _withoutTheory(PendingLesson lesson, Set<int> cardIds) {
    final kept = [
      for (final answer in lesson.theoryExercises)
        if (!cardIds.contains(answer['theory_card_id'])) answer,
    ];
    if (kept.length == lesson.theoryExercises.length) return lesson;
    if (kept.isEmpty && lesson.exercises.isEmpty) return null;
    return PendingLesson(
      id: lesson.id,
      userId: lesson.userId,
      kind: lesson.kind,
      exercises: lesson.exercises,
      savedAt: lesson.savedAt,
      theoryExercises: kept,
      nativeLanguage: kept.isEmpty ? null : lesson.nativeLanguage,
    );
  }

  /// The Course was reset: [userId]'s answers on the theory cards [cardIds], waiting in the
  /// outbox or in a draft, go, so sending them cannot bring the progress back. Their word
  /// exercises stay.
  static Future<void> dropTheoryAnswers({required int userId, required Set<int> cardIds}) =>
      _serial((prefs) async {
        final outbox = _read(prefs);
        final keptOutbox = _stripTheory(outbox, userId, cardIds);
        if (!listEquals(keptOutbox, outbox)) await _write(prefs, keptOutbox);
        final drafts = _readDrafts(prefs);
        final keptDrafts = _stripTheory(drafts, userId, cardIds);
        if (!listEquals(keptDrafts, drafts)) {
          for (final draft in drafts) {
            if (!keptDrafts.any((kept) => kept.id == draft.id)) _running.remove(draft.id);
          }
          await _writeDrafts(prefs, keptDrafts);
        }
      });

  static List<PendingLesson> _stripTheory(List<PendingLesson> lessons, int userId, Set<int> cardIds) => [
        for (final lesson in lessons)
          if (lesson.userId != userId)
            lesson
          else if (_withoutTheory(lesson, cardIds) case final kept?)
            kept,
      ];

  /// As after a restart of the app: no lesson of this run is running any more.
  @visibleForTesting
  static void debugForgetRunningDrafts() => _running.clear();

  /// A fresh store for the next test: a write a finished test left waiting must not hold it up.
  @visibleForTesting
  static void debugReset() {
    _running.clear();
    _queue = Future<void>.value();
  }
}
