import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';

/// Lesson results on the device that the API does not have yet.
///
/// - The draft: the lesson being done, rewritten after every exercise, so a lesson survives
///   the app being closed half-way.
/// - The outbox: finished (or saved) lessons, kept until the API has taken them.
class LessonOutboxStore {
  static const _outboxKey = 'lesson_outbox_v1';
  static const _draftKey = 'lesson_draft_v1';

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

  static PendingLesson? _readDraft(SharedPreferences prefs) {
    final raw = prefs.getString(_draftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return PendingLesson.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// The lessons waiting to be sent, oldest first.
  static Future<List<PendingLesson>> pending() => _serial((prefs) async => _read(prefs));

  /// Puts [lesson] in the outbox (in place of one with the same id) and drops its draft.
  static Future<void> put(PendingLesson lesson) => _serial((prefs) async {
        final lessons = _read(prefs)..removeWhere((other) => other.id == lesson.id);
        await _write(prefs, [...lessons, lesson]);
        if (_readDraft(prefs)?.id == lesson.id) await prefs.remove(_draftKey);
      });

  /// The API has [id], or will never take it.
  static Future<void> remove(String id) => _serial((prefs) async {
        final lessons = _read(prefs);
        final kept = [for (final lesson in lessons) if (lesson.id != id) lesson];
        if (kept.length != lessons.length) await _write(prefs, kept);
      });

  /// The lesson being done, as far as it got.
  static Future<void> saveDraft(PendingLesson lesson) =>
      _serial((prefs) => prefs.setString(_draftKey, jsonEncode(lesson.toJson())));

  /// The lesson [id] was left without saving.
  static Future<void> clearDraft(String id) => _serial((prefs) async {
        if (_readDraft(prefs)?.id == id) await prefs.remove(_draftKey);
      });

  /// A draft left by an earlier run of the app (it was closed during a lesson) goes to the
  /// outbox: what was answered counts.
  static Future<void> adoptDraft({String? exceptId}) => _serial((prefs) async {
        final draft = _readDraft(prefs);
        if (draft == null || draft.id == exceptId) return;
        final lessons = _read(prefs)..removeWhere((other) => other.id == draft.id);
        await _write(prefs, [...lessons, draft]);
        await prefs.remove(_draftKey);
      });
}
