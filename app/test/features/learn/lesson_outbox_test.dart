import 'dart:async';
import 'dart:convert';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

PendingLesson _lesson(String id, {int userId = 7, DateTime? savedAt}) => PendingLesson(
      id: id,
      userId: userId,
      kind: 'learned',
      exercises: const [
        {'lemma_id': 1, 'script_id': 1, 'exercise_type': 'swipe_exercise', 'result': 'success'},
      ],
      savedAt: savedAt ?? DateTime.now(),
    );

Future<List<String>> _waiting() async => [for (final lesson in await LessonOutboxStore.pending()) lesson.id];

void main() {
  final original = LessonService.send;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugForgetRunningDrafts();
  });
  tearDown(() => LessonService.send = original);

  test('a lesson the API takes leaves the outbox', () async {
    final sent = <String>[];
    LessonService.send = (lesson) async => sent.add(lesson.id);

    expect(await LessonService.record(_lesson('a')), isTrue);
    expect(sent, ['a']);
    expect(await _waiting(), isEmpty);
  });

  test('without a connection the lesson waits and goes out later', () async {
    LessonService.send = (_) async => throw NetworkException('offline');
    expect(await LessonService.record(_lesson('a')), isFalse);
    expect(await LessonService.record(_lesson('b')), isFalse);
    expect(await _waiting(), ['a', 'b']);

    final sent = <String>[];
    LessonService.send = (lesson) async => sent.add(lesson.id);
    expect(await LessonService.sendPending(7), 2);
    expect(sent, ['a', 'b']);
    expect(await _waiting(), isEmpty);
  });

  test('a lesson recorded while an earlier flush runs goes out once that flush ends, same id', () async {
    final first = Completer<void>();
    final sent = <String>[];
    LessonService.send = (lesson) async {
      if (lesson.id == 'a') await first.future;
      sent.add(lesson.id);
    };

    final recordA = LessonService.record(_lesson('a'));
    await Future<void>.delayed(Duration.zero);
    var bDone = false;
    final recordB = LessonService.record(_lesson('b')).whenComplete(() => bDone = true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(bDone, isFalse, reason: "b waits for the flush running a's send, then for its own");
    expect(sent, isEmpty);

    first.complete();
    expect(await recordA, isTrue);
    expect(await recordB, isTrue, reason: 'b was sent by a second flush, not left for the next lesson');
    expect(sent, ['a', 'b']);
    expect(await _waiting(), isEmpty);
  });

  test('offline, a lesson recorded during a flush is tried once more and then waits', () async {
    final first = Completer<void>();
    final tries = <String>[];
    LessonService.send = (lesson) async {
      tries.add(lesson.id);
      if (tries.length == 1) await first.future;
      throw NetworkException('offline');
    };

    final recordA = LessonService.record(_lesson('a'));
    await Future<void>.delayed(Duration.zero);
    final recordB = LessonService.record(_lesson('b'));
    await Future<void>.delayed(Duration.zero);
    first.complete();
    expect(await recordA, isFalse);
    expect(await recordB, isFalse);
    expect(tries, ['a', 'a'], reason: 'one more flush, which stops at the first lesson as before; no loop');
    expect(await _waiting(), ['a', 'b']);
  });

  test('a server error, an expired sign-in and a limit are tried again', () async {
    for (final error in [
      ServerException('down', 503),
      AuthenticationException('expired'),
      RateLimitException('slow down'),
    ]) {
      SharedPreferences.setMockInitialValues({});
      LessonService.send = (_) async => throw error;
      expect(await LessonService.record(_lesson('a')), isFalse, reason: '$error');
      expect(await _waiting(), ['a'], reason: '$error');
    }
  });

  test('a lesson the API refuses is dropped and does not hold up the next', () async {
    final sent = <String>[];
    LessonService.send = (lesson) async {
      if (lesson.id == 'bad') throw ValidationException('no');
      sent.add(lesson.id);
    };
    await LessonOutboxStore.put(_lesson('bad'));
    await LessonOutboxStore.put(_lesson('good'));

    expect(await LessonService.sendPending(7), 1);
    expect(sent, ['good']);
    expect(await _waiting(), isEmpty);
  });

  for (final (error, tried, left) in [
    (ServerException('broken', 500), ['a', 'b', 'c'], ['a']),
    (NetworkException('offline'), ['a'], ['a', 'b', 'c']),
  ]) {
    test('the first of three lessons fails (${error.message}): $tried tried, $left left', () async {
      final tries = <String>[];
      LessonService.send = (lesson) async {
        tries.add(lesson.id);
        if (lesson.id == 'a') throw error;
      };
      for (final id in ['a', 'b', 'c']) {
        await LessonOutboxStore.put(_lesson(id));
      }
      expect(await LessonService.sendPending(7), tried.length - 1);
      expect(tries, tried);
      expect(await _waiting(), left);
    });
  }

  test("another account's lessons stay for that account", () async {
    final sent = <String>[];
    LessonService.send = (lesson) async => sent.add(lesson.id);
    await LessonOutboxStore.put(_lesson('theirs', userId: 8));
    await LessonOutboxStore.put(_lesson('mine'));

    expect(await LessonService.sendPending(7), 1);
    expect(sent, ['mine']);
    expect(await _waiting(), ['theirs']);
  });

  test('saving the same lesson twice keeps one', () async {
    await LessonOutboxStore.put(_lesson('a'));
    await LessonOutboxStore.put(_lesson('a'));
    expect(await _waiting(), ['a']);
  });

  test('a draft left by a closed app is adopted; the running lesson and a cleared one are not', () async {
    await LessonOutboxStore.saveDraft(_lesson('running'));
    await LessonOutboxStore.adoptDraft(exceptId: 'running');
    expect(await _waiting(), isEmpty);
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), isEmpty, reason: 'a lesson running in this run of the app keeps its draft');

    await LessonOutboxStore.adoptDraft(id: 'running');
    expect(await _waiting(), ['running'], reason: 'a lesson left without ending: its draft goes out');

    await LessonOutboxStore.saveDraft(_lesson('left'));
    await LessonOutboxStore.clearDraft('left');
    LessonOutboxStore.debugForgetRunningDrafts();
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), ['running']);
  });

  test('two lessons running at once (Learn and Course) each keep their own draft', () async {
    await LessonOutboxStore.saveDraft(_lesson('words'));
    await LessonOutboxStore.saveDraft(_lesson('theory'));
    await LessonOutboxStore.saveDraft(_lesson('words'));
    await LessonOutboxStore.adoptDraft(exceptId: 'words');
    expect(await _waiting(), isEmpty, reason: "one lesson's start never sends the other's half-done lesson");

    await LessonOutboxStore.put(_lesson('words'));
    expect(await _waiting(), ['words']);

    // The app was killed: the next run adopts the draft that was left.
    LessonOutboxStore.debugForgetRunningDrafts();
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), ['words', 'theory']);
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), ['words', 'theory'], reason: 'adopted once');
  });

  test('a draft written by an earlier build (one lesson, not a list) is still adopted', () async {
    SharedPreferences.setMockInitialValues({'lesson_draft_v1': jsonEncode(_lesson('old').toJson())});
    LessonOutboxStore.debugForgetRunningDrafts();
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), ['old']);
  });

  test('a lesson nobody could send for a month is given up', () async {
    await LessonOutboxStore.put(_lesson('old', savedAt: DateTime.now().subtract(const Duration(days: 31))));
    expect(await _waiting(), isEmpty);
  });
}
