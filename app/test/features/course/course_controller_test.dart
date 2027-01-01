import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'course_fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({})); // the outbox: no lesson waits

  test('a pair loads its board and opens the level of the next card', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(2, inDeck: true, bin: 1, due: true),
        courseStep(3, cefr: 'A2'),
      ]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);

    final load = controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.loading, isTrue);
    await load;

    expect(controller.loading, isFalse);
    expect([for (final level in controller.levels) level.cefr], ['A1', 'A2']);
    expect(controller.selectedCefr, 'A2');
    expect(controller.currentStop?.cefr, 'A2');
    expect(controller.currentStop?.cards.single.id, 3);
    expect(CourseLessonCounts.of(controller.levels).dueCount, 1);
    expect(controller.isEmpty, isFalse);
  });

  test('the same pair again does not reload; refresh does, keeping the board on screen', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    expect(service.boardCalls, ['en-it']);

    service.boards['en-it'] = courseBoard([courseStep(1, inDeck: true, bin: 1)]);
    final refresh = controller.refresh();
    expect(controller.loading, isFalse, reason: 'a refresh keeps the board, no placeholder');
    expect(controller.board, isNotNull);
    await refresh;
    expect(service.boardCalls, ['en-it', 'en-it']);
    expect(controller.levels.single.steps.single.inDeck, isTrue);
  });

  test('switching language loads the new pair; a slow old load never lands after it', () async {
    final service = FakeCourseService(boards: {
      'en-es': courseBoard([courseStep(20, title: 'Spanish')], learning: 'es'),
    });
    service.holdBoard('en', 'it');
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);

    final slow = controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'es');
    expect(controller.board?.learningLanguage, 'es');

    service.releaseBoard('en', 'it', courseBoard([courseStep(10, title: 'Italian')]));
    await slow;
    expect(controller.board?.learningLanguage, 'es');
    expect(controller.levels.single.steps.single.id, 20);
  });

  test('a new pair drops the old board at once', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    });
    service.holdBoard('en', 'es');
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');

    final pending = controller.setPair(nativeLanguage: 'en', learningLanguage: 'es');
    expect(controller.board, isNull);
    expect(controller.loading, isTrue);
    service.releaseBoard('en', 'es', courseBoard([], learning: 'es'));
    await pending;
  });

  test('an empty board is honest: no steps yet', () async {
    final controller = CourseController(service: FakeCourseService());
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'lt');
    expect(controller.isEmpty, isTrue);
    expect(controller.failed, isFalse);
  });

  test('a failed load says so and retries', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    })
      ..boardError = NetworkException('offline');
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.failed, isTrue);
    expect(controller.loading, isFalse);

    service.boardError = null;
    await controller.refresh();
    expect(controller.failed, isFalse);
    expect(controller.levels, hasLength(1));
  });

  test('no pair: nothing to load', () async {
    final service = FakeCourseService();
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: null);
    expect(service.boardCalls, isEmpty);
    expect(controller.loading, isFalse);
    expect(controller.board, isNull);
  });

  test('the board belongs to its user: another user with the same pair starts without it', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true)]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(userId: 1, nativeLanguage: 'en', learningLanguage: 'it');
    expect(CourseLessonCounts.of(controller.levels).dueCount, 1);

    service.holdBoard('en', 'it');
    final pending = controller.resume(userId: 2, nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.board, isNull, reason: "the previous user's board is gone at once");
    expect(CourseLessonCounts.of(controller.levels).dueCount, 0);
    expect(controller.loading, isTrue);
    service.releaseBoard('en', 'it', courseBoard([courseStep(1)]));
    await pending;
    expect(CourseLessonCounts.of(controller.levels).dueCount, 0);
  });

  test("another user's failed load shows no board, not the previous user's", () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1, due: true)]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(userId: 1, nativeLanguage: 'en', learningLanguage: 'it');

    service.boardError = NetworkException('offline');
    await controller.resume(userId: 2, nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.board, isNull);
    expect(controller.failed, isTrue);
    expect(CourseLessonCounts.of(controller.levels).dueCount, 0);
  });

  test('forgetUnless drops the board of a user who is no longer signed in, and a load still running',
      () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1)]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(userId: 1, nativeLanguage: 'en', learningLanguage: 'it');

    controller.forgetUnless(1);
    expect(controller.board, isNotNull, reason: 'the same user keeps the board');

    service.holdBoard('en', 'it');
    final refresh = controller.refresh();
    controller.forgetUnless(null);
    expect(controller.board, isNull);
    service.releaseBoard('en', 'it', courseBoard([courseStep(1)]));
    await refresh;
    expect(controller.board, isNull, reason: 'a load started for the old user never lands');

    await controller.resume(userId: 2, nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.board, isNotNull);
  });

  test("the tab opens the current stop's level, not the first fresh card's", () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, inDeck: true, bin: 1),
        courseStep(3, cefr: 'A2'),
      ]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.currentStop?.cefr, 'A2', reason: 'A1 is done: no practice stop holds the path');
    expect(controller.selectedCefr, 'A2');
  });

  test("showCurrentLevel goes back to the current stop's level, whatever level was picked", () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(3, cefr: 'A2'),
      ]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    controller.selectLevel('A1');
    var notified = 0;
    controller.addListener(() => notified++);

    controller.showCurrentLevel();

    expect(controller.selectedCefr, 'A2');
    expect(notified, 1);
    controller.showCurrentLevel();
    expect(notified, 1, reason: 'already there');
  });

  test('showCurrentLevel with every made card done: the level of the last done stop', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 2),
        courseStep(2, inDeck: true, bin: 2, category: 'syntax'),
        courseStep(3, cefr: 'A2', hasCard: false),
      ]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
    controller.selectLevel('A2');

    controller.showCurrentLevel();

    expect(controller.selectedCefr, 'A1', reason: 'the strip shows A1: the page opens there too');
  });

  test("the kept board opens on its current level; a level picked on it stays when the API's comes", () async {
    final steps = [courseStep(1, inDeck: true, bin: 1), courseStep(2, cefr: 'A2')];
    final service = FakeCourseService()
      ..kept['en-it'] = courseBoard(steps)
      ..holdBoard('en', 'it');
    final controller = CourseController(service: service, mayFetch: (_) async => true);
    addTearDown(controller.dispose);

    final load = controller.setPair(userId: 1, nativeLanguage: 'en', learningLanguage: 'it');
    await pumpEventQueue();
    expect(controller.loading, isFalse);
    expect(controller.levels, hasLength(2));
    expect(controller.selectedCefr, 'A2');
    controller.selectLevel('A1');
    service.releaseBoard('en', 'it', courseBoard(steps));
    await load;
    expect(controller.boardIsFresh, isTrue);
    expect(controller.selectedCefr, 'A1');
  });

  test('resume with restart opens the board on its current level again', () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1, inDeck: true, bin: 1), courseStep(2, cefr: 'A2')]),
    });
    final controller = CourseController(service: service);
    addTearDown(controller.dispose);
    Future<void> resume({bool restart = false}) =>
        controller.resume(userId: 1, nativeLanguage: 'en', learningLanguage: 'it', restart: restart);
    await resume();
    controller.selectLevel('A1');
    await resume();
    expect(controller.selectedCefr, 'A1');
    await resume(restart: true);
    expect(controller.selectedCefr, 'A2');
    expect(service.boardCalls, hasLength(3));
  });

  test("the cards of the next lessons are kept once for each board of the API's, not for a kept one", () async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, inDeck: true, bin: 1, due: true),
        courseStep(2, inDeck: true, bin: 1),
        courseStep(3),
        courseStep(4, cefr: 'A2'),
      ]),
    })
      ..kept['en-it'] = courseBoard([courseStep(3)]);
    var online = false;
    final controller = CourseController(service: service, mayFetch: (_) async => online);
    addTearDown(controller.dispose);
    controller.addListener(controller.keepLessonCards);

    await controller.setPair(userId: 1, nativeLanguage: 'en', learningLanguage: 'it');
    expect(controller.board, isNotNull);
    expect(service.keepCalls, isEmpty);

    online = true;
    await controller.refresh();
    controller.selectLevel('A2');
    controller.selectLevel('A1');
    final call = service.keepCalls.single;
    expect((call.userId, call.pair, call.again), (1, 'en-it', false));
    expect(call.ids, [3, 4, 1, 2]);

    service.boards['en-it'] = courseBoard([courseStep(3)]);
    await controller.refresh();
    expect(service.keepCalls.last.ids, [3]);
    expect(service.keepCalls, hasLength(2));
  });
}
