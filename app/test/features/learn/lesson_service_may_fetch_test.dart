import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';

import 'lesson_pack_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final originalSend = LessonService.send;

  /// The lessons handed to the API, oldest first.
  late List<PendingLesson> sends;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    sends = [];
    LessonService.send = (lesson) async => sends.add(lesson);
  });
  tearDown(() => LessonService.send = originalSend);

  void refuseAll() => LessonService.send = (_) async => throw HttpException('no', 500);

  test('true with an empty outbox, and nothing is sent', () async {
    expect(await LessonService.mayFetch(7), isTrue);
    expect(sends, isEmpty);
  });

  test('false while a lesson saved an hour ago is refused', () async {
    await LessonOutboxStore.put(pendingLesson(userId: 7, age: const Duration(hours: 1)));
    refuseAll();
    expect(await LessonService.mayFetch(7), isFalse);
  });

  test('true when the only refused lesson was saved 25 hours ago', () async {
    await LessonOutboxStore.put(pendingLesson(userId: 7, age: const Duration(hours: 25)));
    refuseAll();
    expect(await LessonService.mayFetch(7), isTrue);
  });

  test("another user's waiting lesson does not count", () async {
    await LessonOutboxStore.put(pendingLesson(userId: 8));
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    expect(await LessonService.mayFetch(7), isTrue);
    expect(sends, hasLength(1));
  });

  test('false, and nothing thrown, on an error', () async {
    await LessonOutboxStore.put(pendingLesson(userId: 7));
    LessonService.send = (_) async => throw StateError('broken');
    expect(await LessonService.mayFetch(7), isFalse);
  });

  group('the sent signal', () {
    late int told;
    setUp(() {
      told = 0;
      LessonService.sentCount.addListener(() => told++);
    });

    test('fires once for the lessons a run took, whoever waited for it', () async {
      await LessonOutboxStore.put(pendingLesson(userId: 7, id: 'a'));
      await LessonOutboxStore.put(pendingLesson(userId: 7, id: 'b'));
      await Future.wait([LessonService.mayFetch(7), LessonService.sendPending(7)]);
      expect(told, 1);
      expect(LessonService.sentCount.value, 2);
      await LessonService.record(pendingLesson(userId: 7, id: 'c'));
      expect(told, 2);
    });

    test('is silent when nothing waits, and when the API takes none', () async {
      await LessonService.mayFetch(7);
      refuseAll();
      await LessonOutboxStore.put(pendingLesson(userId: 7));
      await LessonService.mayFetch(7);
      expect(told, 0);
    });
  });
}
