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

  setUp(() => SharedPreferences.setMockInitialValues({}));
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
    expect(await _waiting(), ['running']);

    await LessonOutboxStore.saveDraft(_lesson('left'));
    await LessonOutboxStore.clearDraft('left');
    await LessonOutboxStore.adoptDraft();
    expect(await _waiting(), ['running']);
  });

  test('a lesson nobody could send for a month is given up', () async {
    await LessonOutboxStore.put(_lesson('old', savedAt: DateTime.now().subtract(const Duration(days: 31))));
    expect(await _waiting(), isEmpty);
  });
}
