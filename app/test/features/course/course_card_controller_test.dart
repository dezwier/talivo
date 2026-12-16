import 'dart:async';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theory_card_fixtures.dart';

class _Transport implements CourseTransport {
  Object? reply;
  Object? error;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    if (error != null) throw error!;
    return reply;
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async => reply;
}

void main() {
  final original = LessonService.send;
  late List<PendingLesson> sent;

  CourseCardController controller({CourseService service = const CourseService()}) =>
      CourseCardController.recordingLessons(userId: 7, nativeLanguage: 'en', service: service);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent = [];
    LessonService.send = (lesson) async => sent.add(lesson);
  });
  tearDown(() => LessonService.send = original);

  test('recorded completes only once every answer was tried', () async {
    final slow = Completer<void>();
    final c = CourseCardController(recorder: (answer, kind) => slow.future)..show(ruleFirstCard());
    addTearDown(c.dispose);
    unawaited(c.addToDeck());
    var done = false;
    unawaited(c.recorded.then((_) => done = true));
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    slow.complete();
    await c.recorded;
    expect(done, isTrue);
  });

  test('a new card shows its front; adding it records a discovery lesson of kind new', () async {
    final c = controller()..show(ruleFirstCard());
    expect(c.stage, TheoryCardStage.front);
    expect(c.canAdd, isTrue);

    await c.addToDeck();

    final lesson = sent.single;
    expect(lesson.kind, 'new');
    expect(lesson.userId, 7);
    expect(lesson.nativeLanguage, 'en');
    expect(lesson.exercises, isEmpty);
    final item = lesson.theoryExercises.single;
    expect(item['theory_card_id'], 11);
    expect(item['theory_question_id'], isNull);
    expect(item['exercise_type'], 'theory_discovery');
    expect(item['result'], 'success');
    expect(c.added, isTrue);
    expect(c.canAdd, isFalse);
    expect(c.stage, TheoryCardStage.question);
    expect(c.practicing, isTrue);
  });

  test('the practice question after adding is not recorded', () async {
    final c = controller()..show(ruleFirstCard());
    await c.addToDeck();
    await c.answer(TheoryResult.fail);

    expect(sent, hasLength(1));
    expect(c.stage, TheoryCardStage.answered);
    expect(c.lastResult, TheoryResult.fail);
  });

  test('practice can be skipped back to the front', () async {
    final c = controller()..show(ruleFirstCard());
    await c.addToDeck();
    c.skipPractice();
    expect(c.stage, TheoryCardStage.front);
    expect(c.canAdd, isFalse);
  });

  test('a card in the deck asks its question first and records the answer as learned', () async {
    final c = controller()..show(questionFirstCard());
    expect(c.stage, TheoryCardStage.question);
    expect(c.canAdd, isFalse);

    await c.answer(TheoryResult.hint);

    final item = sent.single.theoryExercises.single;
    expect(sent.single.kind, 'learned');
    expect(item['theory_card_id'], 12);
    expect(item['theory_question_id'], 31);
    expect(item['exercise_type'], 'theory_question');
    expect(item['result'], 'hint');
    expect(c.stage, TheoryCardStage.answered);
  });

  test('a question is answered once', () async {
    final c = controller()..show(questionFirstCard());
    await c.answer(TheoryResult.success);
    await c.answer(TheoryResult.fail);
    expect(sent, hasLength(1));
    expect(c.answers.single.result, TheoryResult.success);
  });

  test('every answer is its own lesson with its own id', () async {
    final c = controller()..show(ruleFirstCard());
    await c.addToDeck();
    c.show(questionFirstCard());
    await c.answer(TheoryResult.success);
    expect(sent.map((l) => l.id).toSet(), hasLength(2));
  });

  test('without a question a new card shows its front only, after adding too', () async {
    final c = controller()..show(ruleFirstCard(question: false));
    expect(c.stage, TheoryCardStage.front);
    await c.addToDeck();
    expect(c.stage, TheoryCardStage.front);
    expect(sent.single.kind, 'new');
  });

  test('a card in the deck without a question shows its front and records nothing', () async {
    final c = controller()..show(questionFirstCard(question: false));
    expect(c.stage, TheoryCardStage.front);
    expect(c.canAdd, isFalse);
    await c.answer(TheoryResult.success);
    expect(sent, isEmpty);
  });

  test('offline, the answer stays in the outbox and is sent later with the same id', () async {
    LessonService.send = (lesson) async => throw NetworkException('offline');
    final c = controller()..show(questionFirstCard());
    await c.answer(TheoryResult.success);

    final waiting = await LessonOutboxStore.pending();
    expect(waiting, hasLength(1));

    LessonService.send = (lesson) async => sent.add(lesson);
    expect(await LessonService.sendPending(7), 1);
    expect(sent.single.id, waiting.single.id);
  });

  test('without a signed-in user a new card cannot be added and nothing is recorded', () async {
    final c = CourseCardController.recordingLessons(userId: null, nativeLanguage: null)..show(ruleFirstCard());
    expect(c.canAdd, isFalse);
    await c.addToDeck();
    expect(sent, isEmpty);
    expect(c.added, isFalse);
    expect(c.stage, TheoryCardStage.front);
  });

  group('times', () {
    final t0 = DateTime.utc(2026, 12, 16, 10);
    late DateTime now;
    late List<TheoryAnswer> got;
    CourseCardController timed() =>
        CourseCardController(recorder: (answer, kind) async => got.add(answer), clock: () => now);

    setUp(() {
      now = t0;
      got = [];
    });

    test('a discovery runs from showing the card to adding it', () async {
      final c = timed()..show(ruleFirstCard());
      now = t0.add(const Duration(seconds: 20));
      await c.addToDeck();
      expect(got.single.startTime, t0);
      expect(got.single.endTime, t0.add(const Duration(seconds: 20)));
    });

    test('a question runs from showing it to answering it', () async {
      final c = timed()..show(questionFirstCard());
      now = t0.add(const Duration(seconds: 9));
      await c.answer(TheoryResult.success);
      expect(got.single.startTime, t0);
      expect(got.single.endTime, t0.add(const Duration(seconds: 9)));
    });
  });

  test('another recorder gets the answers instead (a review bundles them)', () async {
    final got = <String>[];
    final c = CourseCardController(recorder: (answer, kind) async => got.add('$kind ${answer.exerciseType.apiValue}'))
      ..show(questionFirstCard());
    await c.answer(TheoryResult.success);
    expect(got, ['learned theory_question']);
    expect(sent, isEmpty);
  });

  test('opening a card loads it; a missing card is unavailable; an error can be retried', () async {
    final transport = _Transport()..reply = questionFirstJson();
    final c = controller(service: CourseService(transport: transport));
    final opening = c.open(12);
    expect(c.stage, TheoryCardStage.loading);
    await opening;
    expect(c.card?.id, 12);
    expect(c.stage, TheoryCardStage.question);

    transport.error = NotFoundException('gone');
    await c.open(13);
    expect(c.stage, TheoryCardStage.unavailable);
    expect(c.card, isNull);

    transport.error = NetworkException('offline');
    await c.open(13);
    expect(c.stage, TheoryCardStage.failed);

    transport
      ..error = null
      ..reply = ruleFirstJson();
    await c.retry();
    expect(c.stage, TheoryCardStage.front);
  });
}
