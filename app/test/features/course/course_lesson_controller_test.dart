import 'dart:async';
import 'dart:math';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_lesson_controller.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

/// Answers `POST /course/review` with the cards asked; [asked] has their ids, a list a request.
class _CardsTransport implements CourseTransport {
  final asked = <List<int>>[];

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    asked.add((body! as Map)['card_ids'] as List<int>);
    return [for (final id in asked.last) ruleFirstJson(id: id)];
  }

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

CourseLessonCounts _counts(List<CourseStep> steps) => CourseLessonCounts.of(courseBoardLevels(courseBoard(steps)));

void main() {
  final original = LessonService.send;
  late List<PendingLesson> sent;
  late AuthProvider auth;
  late FakeCourseService service;
  late CourseLessonController lesson;

  setUp(() {
    mockAudioPlayerChannels();
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugForgetRunningDrafts();
    sent = [];
    LessonService.send = (lesson) async => sent.add(lesson);
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'it',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    service = FakeCourseService(cards: {
      for (final id in [21, 22, 23, 24]) id: ruleFirstCard(id: id, title: 'Card $id'),
    });
    lesson = CourseLessonController(auth: auth, service: service);
  });
  tearDown(() {
    LessonService.send = original;
    lesson.dispose();
    auth.dispose();
  });

  Future<CourseLessonStart> start(CourseLessonKind kind, List<CourseStep> steps) =>
      lesson.start(kind, userId: 7, nativeLanguage: 'en', learningLanguage: 'it', counts: _counts(steps));

  /// Answers every exercise as the carousel would: a discovery read, a question right.
  void answerAll() {
    for (final exercise in lesson.exercises) {
      lesson.startExerciseTracking(exercise);
      lesson.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);
    }
  }

  test('New: the next four cards of the current stop, four discoveries then four questions, one lesson of kind new', () async {
    final steps = [
      courseStep(20, inDeck: true, bin: 1),
      courseStep(21),
      courseStep(22),
      courseStep(23),
      courseStep(24),
      courseStep(25),
      courseStep(26),
      courseStep(27),
    ];
    expect(await start(CourseLessonKind.learn, steps), CourseLessonStart.started);

    expect(service.reviewCalls.single['card_ids'], [21, 22, 23, 24]);
    expect(lesson.isActive, isTrue);
    expect(lesson.kind, CourseLessonKind.learn);
    expect([for (final e in lesson.exercises) e.type], [
      ...List.filled(4, ExerciseType.theoryDiscovery),
      ...List.filled(4, ExerciseType.theoryQuestion),
    ]);
    expect([for (final e in lesson.exercises.take(4)) e.theoryCard!.id], [21, 22, 23, 24]);

    answerAll();
    lesson.finish();
    expect(lesson.showReport, isTrue);
    expect(lesson.isActive, isFalse);
    expect(await lesson.recorded, isTrue);

    final completed = sent.single;
    expect(completed.kind, 'new');
    expect(completed.nativeLanguage, 'en');
    expect(completed.exercises, isEmpty);
    expect(completed.theoryExercises, hasLength(8));
    expect([for (final a in completed.theoryExercises) a['exercise_type']],
        [...List.filled(4, 'theory_discovery'), ...List.filled(4, 'theory_question')]);
    expect(lesson.theoryAnswers, hasLength(8), reason: 'the report shows them');
  });

  test('New keeps the board order, whatever order the server answers in', () async {
    service = FakeCourseService(cards: {
      for (final id in [21, 22]) id: ruleFirstCard(id: id),
    });
    lesson.dispose();
    lesson = CourseLessonController(auth: auth, service: service);
    await start(CourseLessonKind.learn, [courseStep(22, step: 1), courseStep(21, step: 2)]);
    expect(service.reviewCalls.single['card_ids'], [22, 21]);
    expect([for (final e in lesson.exercises.take(2)) e.theoryCard!.id], [22, 21]);
  });

  test('a card whose question cannot be played: its discovery only', () async {
    service.cards[21] = ruleFirstCard(id: 21, question: false);
    await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
    expect([for (final e in lesson.exercises) '${e.type.apiValue}:${e.theoryCard!.id}'],
        ['theory_discovery:21', 'theory_discovery:22', 'theory_question:22']);
  });

  test('Review: the due cards, questions only, kind learned', () async {
    service.cards.addAll({31: questionFirstCard(id: 31), 32: questionFirstCard(id: 32)});
    await start(CourseLessonKind.review, [for (final id in [31, 32]) courseStep(id, inDeck: true, bin: 2, due: true)]);
    expect((service.reviewCalls.single['card_ids']! as List).toSet(), {31, 32});
    expect(service.reviewCalls.single['due_only'], isTrue);
    expect(service.reviewCalls.single['max_n'], 2);
    expect(lesson.exercises.every((e) => e.type == ExerciseType.theoryQuestion), isTrue);
    expect(lesson.exercises, hasLength(2));

    answerAll();
    lesson.finish();
    await lesson.recorded;
    expect(sent.single.kind, 'learned');
    expect(sent.single.theoryExercises, hasLength(2));
  });

  test('Practice: cards of the deck, questions only, kind practice', () async {
    service.cards[31] = questionFirstCard(id: 31);
    service.cards[32] = questionFirstCard(id: 32);
    await start(CourseLessonKind.practice, [
      courseStep(31, inDeck: true, bin: 2),
      courseStep(32, inDeck: true, bin: 3),
      courseStep(33),
    ]);
    expect((service.reviewCalls.single['card_ids']! as List).toSet(), {31, 32});
    expect(service.reviewCalls.single['max_n'], 2);
    expect(lesson.exercises.every((e) => e.type == ExerciseType.theoryQuestion), isTrue);

    answerAll();
    lesson.finish();
    await lesson.recorded;
    expect(sent.single.kind, 'practice');
  });

  test('Practice asks its cards in the shuffled order, not the server\'s course order', () async {
    service.inCourseOrder = true;
    for (var id = 40; id < 54; id++) {
      service.cards[id] = questionFirstCard(id: id);
    }
    final deck = [for (var id = 40; id < 54; id++) courseStep(id, inDeck: true, bin: 1)];
    lesson.dispose();
    lesson = CourseLessonController(auth: auth, service: service, random: Random(7));
    await lesson.start(
      CourseLessonKind.practice,
      userId: 7,
      nativeLanguage: 'en',
      learningLanguage: 'it',
      counts: _counts(deck),
    );
    final asked = (service.reviewCalls.single['card_ids']! as List).cast<int>();
    expect(asked, isNot([for (final step in deck) step.id].take(asked.length)), reason: 'the seed shuffles');
    expect([for (final e in lesson.exercises) e.theoryCard!.id], asked);
  });

  test('nothing to ask (nothing due on the server after all): no empty lesson', () async {
    expect(await start(CourseLessonKind.review, [courseStep(31, inDeck: true, bin: 2, due: true)]),
        CourseLessonStart.nothingToAsk);
    expect(lesson.onScreen, isFalse);
    expect(await start(CourseLessonKind.learn, [courseStep(1, hasCard: false)]), CourseLessonStart.nothingToAsk);
    expect(service.reviewCalls, hasLength(1), reason: 'New without new cards asks the server nothing');
  });

  test('cards that do not load: the lesson does not start', () async {
    service.reviewError = NetworkException('offline');
    expect(await start(CourseLessonKind.learn, [courseStep(21)]), CourseLessonStart.failed);
    expect(lesson.onScreen, isFalse);
    expect(lesson.starting, isNull);
  });

  group('kept cards', () {
    void keep(Iterable<TheoryCard> cards) => service.keptBodies.addAll({for (final card in cards) card.id: card});
    List<int> lessonIds() => {for (final e in lesson.exercises) e.theoryCard!.id}.toList();
    List<CourseStep> due(int count) =>
        [for (var id = 31; id < 31 + count; id++) courseStep(id, inDeck: true, bin: 2, due: true)];

    test('with every card kept a lesson starts with no request', () async {
      service.reviewError = NetworkException('offline');
      keep([for (final id in [21, 22]) ruleFirstCard(id: id)]);
      keep([for (final id in [31, 41]) questionFirstCard(id: id)]);
      final steps = [courseStep(21), courseStep(22), ...due(1), courseStep(41, inDeck: true, bin: 1)];
      for (final (kind, ids) in [
        (CourseLessonKind.learn, [21, 22]),
        (CourseLessonKind.review, [31]),
        (CourseLessonKind.practice, [41]),
      ]) {
        expect(await start(kind, steps), CourseLessonStart.started);
        expect(lessonIds(), ids);
        await lesson.leave(save: false);
      }
      expect(service.reviewCalls, isEmpty);
    });

    test('an unfiltered Review asks the first 10 due cards of the board, in no order', () async {
      keep([for (var id = 31; id < 46; id++) questionFirstCard(id: id)]);
      lesson.dispose();
      lesson = CourseLessonController(auth: auth, service: service, random: Random(7));
      expect(await start(CourseLessonKind.review, due(15)), CourseLessonStart.started);
      final first = [for (var id = 31; id < 41; id++) id];
      expect(lessonIds(), unorderedEquals(first));
      expect(lessonIds(), isNot(first), reason: 'cards learned together fall due together: not in the order learned');
    });

    test('a filtered Review asks 10 cards at most too', () async {
      keep([for (var id = 31; id < 46; id++) questionFirstCard(id: id)]);
      final counts = CourseLessonCounts.of(courseBoardLevels(courseBoard(due(15))), where: (step) => step.id > 32);
      await lesson.start(CourseLessonKind.review,
          userId: 7, nativeLanguage: 'en', learningLanguage: 'it', counts: counts);
      expect(lessonIds(), unorderedEquals([for (var id = 33; id < 43; id++) id]));
    });

    test('some cards kept: only the others are fetched, and the order of the board stays', () async {
      keep([ruleFirstCard(id: 21), ruleFirstCard(id: 23)]);
      await start(CourseLessonKind.learn, [for (var id = 21; id <= 24; id++) courseStep(id)]);
      expect(service.reviewCalls.single['card_ids'], [22, 24]);
      expect(service.reviewCalls.single['max_n'], 2);
      expect(lessonIds(), [21, 22, 23, 24]);
    });

    test('some cards kept and the request for the rest fails: it starts with the kept ones', () async {
      service.reviewError = NetworkException('offline');
      keep([ruleFirstCard(id: 22)]);
      expect(await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]), CourseLessonStart.started);
      expect(lessonIds(), [22]);
    });

    group('the request for the missing cards fails', () {
      setUp(() => service.reviewError = NetworkException('offline'));
      List<CourseStep> practice(int count) =>
          [for (var id = 101; id < 101 + count; id++) courseStep(id, inDeck: true, bin: 2)];

      test('Practice fills up with kept cards to practise: always ten when a hundred of 300 are kept', () async {
        keep([for (var id = 101; id <= 200; id++) questionFirstCard(id: id)]);
        final seen = <int>{};
        for (var seed = 0; seed < 40; seed++) {
          final lesson = CourseLessonController(auth: auth, service: service, random: Random(seed));
          addTearDown(lesson.dispose);
          expect(
              await lesson.start(CourseLessonKind.practice,
                  userId: 7, nativeLanguage: 'en', learningLanguage: 'it', counts: _counts(practice(300))),
              CourseLessonStart.started);
          final ids = {for (final e in lesson.exercises) e.theoryCard!.id};
          expect(ids, hasLength(10));
          seen.addAll(ids);
        }
        expect(seen.length, greaterThan(60), reason: 'at random from all that is kept');
      });

      test('Practice after a fetch ahead that was cut short: the few kept cards, every time', () async {
        keep([for (final id in [103, 250]) questionFirstCard(id: id)]);
        keep([ruleFirstCard(id: 21)]); // kept, not in practice
        for (var i = 0; i < 20; i++) {
          expect(await start(CourseLessonKind.practice, [courseStep(21), ...practice(300)]), CourseLessonStart.started);
          expect(lessonIds(), unorderedEquals([103, 250]));
          await lesson.leave(save: false);
        }
      });

      test('a Review fills up with the kept due cards after the first ten; under a filter with those that pass it',
          () async {
        keep([for (final id in [31, 33, 44, 45]) questionFirstCard(id: id)]);
        expect(await start(CourseLessonKind.review, due(15)), CourseLessonStart.started);
        expect(lessonIds(), unorderedEquals([31, 33, 44, 45]));
        await lesson.leave(save: false);

        final counts = CourseLessonCounts.of(courseBoardLevels(courseBoard(due(15))), where: (step) => step.id > 33);
        await lesson.start(CourseLessonKind.review,
            userId: 7, nativeLanguage: 'en', learningLanguage: 'it', counts: counts);
        expect(lessonIds(), unorderedEquals([44, 45]), reason: 'none of its first ten is kept');
      });

      test('New fills up with the next kept new cards along the path, as many as it would have', () async {
        keep([for (final id in [20, 22, 24, 25, 26]) ruleFirstCard(id: id)]);
        final steps = [courseStep(20, inDeck: true, bin: 1), for (var id = 21; id <= 26; id++) courseStep(id)];
        expect(_counts(steps).newCardIds, [21, 22, 23]);
        expect(await start(CourseLessonKind.learn, steps), CourseLessonStart.started);
        expect(lessonIds(), [22, 24, 25]);
      });

      test('no kept card the lesson could ask: failed', () async {
        keep([ruleFirstCard(id: 21), questionFirstCard(id: 101)]);
        for (final (kind, steps) in [
          (CourseLessonKind.practice, [courseStep(21), ...due(1), courseStep(102, inDeck: true, bin: 1)]),
          (CourseLessonKind.review, [courseStep(21), ...due(1), courseStep(101, inDeck: true, bin: 1)]),
          (CourseLessonKind.learn, [courseStep(22), courseStep(101, inDeck: true, bin: 1)]),
        ]) {
          expect(await start(kind, steps), CourseLessonStart.failed, reason: '$kind');
        }
      });
    });

    group('the request for the missing cards hangs', () {
      final steps = [for (var id = 101; id <= 400; id++) courseStep(id, inDeck: true, bin: 2)];
      CourseLessonStart? result;
      setUp(() {
        result = null;
        for (final step in steps) {
          service.cards[step.id] = questionFirstCard(id: step.id);
        }
      });

      testWidgets('enough kept cards to fill the lesson: it starts with them after 3 seconds', (tester) async {
        keep([for (var id = 101; id <= 110; id++) questionFirstCard(id: id)]);
        service.heldReview = Completer<void>(); // in the test's own zone
        unawaited(start(CourseLessonKind.practice, steps).then((started) => result = started));
        await tester.pump(const Duration(milliseconds: 2900));
        expect(result, isNull);
        await tester.pump(const Duration(milliseconds: 200));
        expect(result, CourseLessonStart.started);
        expect(lessonIds(), unorderedEquals([for (var id = 101; id <= 110; id++) id]));
      });

      testWidgets('too few kept cards to fill the lesson: it waits for the request', (tester) async {
        keep([for (var id = 101; id <= 109; id++) questionFirstCard(id: id)]);
        service.heldReview = Completer<void>(); // in the test's own zone
        unawaited(start(CourseLessonKind.practice, steps).then((started) => result = started));
        await tester.pump(const Duration(seconds: 20));
        expect(result, isNull);
        service.heldReview!.complete();
        await tester.pump();
        expect(result, CourseLessonStart.started);
        expect(lessonIds(), hasLength(10));
        expect(lessonIds(), containsAll(service.reviewCalls.single['card_ids']! as List<int>));
      });
    });

    test('with a connection the pick stays as it is, in one request, though other cards are kept', () async {
      keep([for (var id = 150; id <= 200; id++) questionFirstCard(id: id)]);
      for (var id = 101; id <= 400; id++) {
        service.cards[id] = questionFirstCard(id: id);
      }
      final steps = [for (var id = 101; id <= 400; id++) courseStep(id, inDeck: true, bin: 2)];
      lesson.dispose();
      lesson = CourseLessonController(auth: auth, service: service, random: Random(7));
      await start(CourseLessonKind.practice, steps);
      final pick = coursePracticeCardIds([for (final step in steps) step.id], random: Random(7));
      expect(lessonIds(), pick);
      expect(service.reviewCalls.single['card_ids'], [for (final id in pick) if (id < 150 || id > 200) id]);
    });

    test('no card kept and the request fails: failed', () async {
      service.reviewError = NetworkException('offline');
      keep([ruleFirstCard(id: 99)]);
      expect(await start(CourseLessonKind.learn, [courseStep(21)]), CourseLessonStart.failed);
      expect(lesson.onScreen, isFalse);
    });

    test('with no card kept and a connection, the cards are fetched as now (one request)', () async {
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      expect(service.reviewCalls.single['card_ids'], [21, 22]);
      expect(service.reviewCalls.single['due_only'], isNull);
    });

    test('New: the board says which cards are new, whatever bin a kept body has; a fetched one in the deck is left out',
        () async {
      keep([questionFirstCard(id: 21)]); // its body: bin 2
      service.cards[22] = questionFirstCard(id: 22);
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22), courseStep(23)]);
      expect(lessonIds(), [21, 23]);
    });

    test('once the API has the lesson, its cards are kept again, each with its next question', () async {
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      answerAll();
      lesson.finish();
      await lesson.recorded;
      await pumpEventQueue();
      final call = service.keepCalls.single;
      expect((call.userId, call.pair, call.again), (7, 'en-it', true));
      expect(call.ids, [21, 22]);

      lesson.closeReport();
      await start(CourseLessonKind.learn, [courseStep(23)]);
      lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.succeeded);
      await lesson.leave(save: true);
      await pumpEventQueue();
      expect(service.keepCalls.last.ids, [23]);
    });

    test('a lesson that waits in the outbox, or is dropped, asks for nothing', () async {
      await start(CourseLessonKind.learn, [courseStep(21)]);
      answerAll();
      await lesson.leave(save: false);
      LessonService.send = (_) async => throw NetworkException('offline');
      await start(CourseLessonKind.learn, [courseStep(21)]);
      answerAll();
      lesson.finish();
      await lesson.recorded;
      await pumpEventQueue();
      expect(service.keepCalls, isEmpty);
    });
  });

  test('a lesson that waits in the outbox makes the kept cards old: once it is taken, all are fetched again', () async {
    final api = _CardsTransport();
    final real = CourseService(transport: api);
    Future<void> keepCards() =>
        real.keepCards(userId: 7, nativeLanguage: 'en', learningLanguage: 'it', ids: [21, 22, 31]);
    await keepCards();
    await keepCards();
    expect(api.asked, [
      [21, 22, 31]
    ]);

    LessonService.send = (_) async => throw NetworkException('offline');
    lesson.dispose();
    lesson = CourseLessonController(auth: auth, service: real);
    await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
    answerAll();
    lesson.finish();
    expect(await lesson.recorded, isFalse);
    await pumpEventQueue();
    await keepCards();
    expect(api.asked, hasLength(1), reason: 'the lesson still waits');

    LessonService.send = (lesson) async => sent.add(lesson);
    await keepCards();
    await keepCards();
    expect(sent, hasLength(1));
    expect(api.asked, [
      [21, 22, 31],
      [21, 22, 31]
    ]);
  });

  test('a second start while one loads does nothing', () async {
    service.heldReview = Completer<void>();
    final first = start(CourseLessonKind.learn, [courseStep(21)]);
    expect(lesson.starting, CourseLessonKind.learn);
    expect(await start(CourseLessonKind.learn, [courseStep(21)]), CourseLessonStart.busy);
    service.heldReview!.complete();
    expect(await first, CourseLessonStart.started);
  });

  test('killed mid-lesson: the answers so far are in the draft and go out on the next run, once', () async {
    await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
    final first = lesson.exercises.first;
    lesson.startExerciseTracking(first);
    lesson.completeExerciseTracking(first, ExerciseOutcome.succeeded);
    lesson.completeExerciseTracking(first, ExerciseOutcome.succeeded); // shown again: recorded once
    await Future<void>.delayed(Duration.zero);

    // The next run of the app sends what was left (LearnController.sendSavedLessons does this).
    LessonOutboxStore.debugForgetRunningDrafts();
    await LessonOutboxStore.adoptDraft();
    expect(await LessonService.sendPending(7), 1);
    final left = sent.single;
    expect(left.kind, 'new');
    expect(left.theoryExercises.single['theory_card_id'], 21);
    expect(left.nativeLanguage, 'en');
    expect(await LessonService.sendPending(7), 0, reason: 'sent once');
  });

  test('a lesson running is not sent by another lesson starting meanwhile', () async {
    await start(CourseLessonKind.learn, [courseStep(21)]);
    final first = lesson.exercises.first;
    lesson.completeExerciseTracking(first, ExerciseOutcome.succeeded);
    await Future<void>.delayed(Duration.zero);
    await LessonOutboxStore.adoptDraft(exceptId: 'a learn lesson');
    expect(await LessonOutboxStore.pending(), isEmpty);
  });

  test('left with Save: what was answered goes out as one lesson; with Discard nothing does', () async {
    await start(CourseLessonKind.learn, [courseStep(21)]);
    lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.succeeded);
    expect(await lesson.leave(save: true), isTrue);
    expect(lesson.onScreen, isFalse);
    expect(sent.single.theoryExercises, hasLength(1));

    await start(CourseLessonKind.learn, [courseStep(21)]);
    lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.succeeded);
    expect(await lesson.leave(save: false), isFalse);
    await Future<void>.delayed(Duration.zero);
    LessonOutboxStore.debugForgetRunningDrafts();
    await LessonOutboxStore.adoptDraft();
    expect(await LessonOutboxStore.pending(), isEmpty, reason: 'its draft went with it');
    expect(sent, hasLength(1));
  });

  test('signed out mid-lesson: the answers are kept for that user', () async {
    LessonService.send = (_) async => throw NetworkException('offline');
    await start(CourseLessonKind.learn, [courseStep(21)]);
    lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.succeeded);
    lesson.abandon();
    expect(lesson.onScreen, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final waiting = await LessonOutboxStore.pending();
    expect(waiting.single.userId, 7);
    expect(waiting.single.theoryExercises, hasLength(1));
  });

  group('onAnswersKept', () {
    late List<({Set<int> learned, Set<int> reviewed})> told;
    setUp(() {
      told = [];
      lesson.onAnswersKept = ({required learned, required reviewed}) async {
        told.add((learned: learned, reviewed: reviewed));
      };
      for (final id in [31, 32]) {
        service.cards[id] = questionFirstCard(id: id);
      }
    });

    void answerFirst() => lesson.completeExerciseTracking(lesson.exercises.first, ExerciseOutcome.failed);

    void expectTold({Set<int> learned = const {}, Set<int> reviewed = const {}}) {
      expect(told, hasLength(1));
      expect(told.single.learned, learned);
      expect(told.single.reviewed, reviewed);
    }

    test('a finished New lesson tells its cards as learned, once', () async {
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      answerAll();
      expect(told, isEmpty, reason: 'not before the lesson ends');
      lesson.finish();
      expectTold(learned: {21, 22});
      await lesson.recorded;
      lesson.abandon(); // the languages change under its report
      expect(told, hasLength(1));
    });

    test('the lesson is in the outbox by then', () async {
      LessonService.send = (_) async => throw NetworkException('offline');
      late Future<List<PendingLesson>> waiting;
      lesson.onAnswersKept = ({required learned, required reviewed}) async => waiting = LessonOutboxStore.pending();
      await start(CourseLessonKind.learn, [courseStep(21)]);
      answerAll();
      lesson.finish();
      expect(await waiting, hasLength(1));
    });

    test('a Review tells them as reviewed', () async {
      await start(CourseLessonKind.review, [for (final id in [31, 32]) courseStep(id, inDeck: true, bin: 2, due: true)]);
      answerAll();
      lesson.finish();
      expectTold(reviewed: {31, 32});
    });

    test('a Practice tells nothing', () async {
      await start(CourseLessonKind.practice, [courseStep(31, inDeck: true, bin: 2)]);
      answerAll();
      lesson.finish();
      await lesson.recorded;
      expect(told, isEmpty);
    });

    test('left with Save: the cards answered so far; without it, or without answers: nothing', () async {
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      answerFirst();
      await lesson.leave(save: false);
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      await lesson.leave(save: true);
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      lesson.finish();
      lesson.closeReport();
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      lesson.abandon();
      expect(told, isEmpty);

      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      answerFirst();
      await lesson.leave(save: true);
      expectTold(learned: {21});
    });

    test('abandoned: what was answered', () async {
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22)]);
      answerFirst();
      lesson.abandon();
      expectTold(learned: {21});
    });

    test('trouble in it does not reach the lesson', () async {
      lesson.onAnswersKept = ({required learned, required reviewed}) async => throw StateError('no');
      await start(CourseLessonKind.learn, [courseStep(21)]);
      answerAll();
      lesson.finish();
      expect(await lesson.recorded, isTrue);
      expect(lesson.showReport, isTrue);
    });
  });

  test('closing the report clears the lesson', () async {
    await start(CourseLessonKind.learn, [courseStep(21)]);
    answerAll();
    lesson.finish();
    await lesson.recorded;
    lesson.closeReport();
    expect(lesson.onScreen, isFalse);
    expect(lesson.theoryAnswers, isEmpty);
    expect(lesson.exercises, isEmpty);
  });

  test('nothing answered: finishing sends nothing', () async {
    await start(CourseLessonKind.learn, [courseStep(21)]);
    lesson.finish();
    expect(await lesson.recorded, isFalse);
    expect(sent, isEmpty);
  });

  test('every exercise is a theory exercise with its card', () async {
    await start(CourseLessonKind.learn, [courseStep(21)]);
    expect(lesson.exercises.every((Exercise e) => e.isTheory && e.theoryCard is TheoryCard), isTrue);
  });

  group('example audio', () {
    late List<String> played;

    setUp(() async {
      played = [];
      LemmaAudioService.debugPlayUrl = (url) async => played.add(url);
      await start(CourseLessonKind.learn, [courseStep(21), courseStep(22), courseStep(23)]);
    });
    tearDown(() => LemmaAudioService.debugPlayUrl = null);

    /// The ask for an example's clip is under way; [move] happens; then the ask is answered.
    Future<void> askThen(void Function() move) async {
      final ask = Completer<String>();
      final playing = LemmaAudioService.playResolved(() => ask.future);
      move();
      ask.complete('https://media.example/late.mp3');
      await playing;
    }

    test('next, previous, finish and leave stop an example still being made', () async {
      await askThen(lesson.next);
      expect(played, isEmpty, reason: 'next');
      await askThen(lesson.previous);
      expect(played, isEmpty, reason: 'previous');
      await askThen(lesson.finish);
      expect(played, isEmpty, reason: 'finish');
    });

    test('leaving the lesson stops it too', () async {
      await askThen(() => unawaited(lesson.leave(save: false)));
      expect(played, isEmpty);
    });
  });
}
