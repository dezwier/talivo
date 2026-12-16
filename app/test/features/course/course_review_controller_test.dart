import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_review_controller.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:flutter_test/flutter_test.dart';

import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

TheoryCard _due(int id, {bool question = true, String face = 'question'}) => TheoryCard.fromJson({
      ...questionFirstJson(question: question),
      'id': id,
      'face_first': face,
    });

void main() {
  late List<PendingLesson> sent;
  late FakeCourseService service;

  CourseReviewController review({int? userId = 7}) {
    final controller = CourseReviewController(
      userId: userId,
      nativeLanguage: 'en',
      learningLanguage: 'it',
      service: service,
      sender: (lesson) async => sent.add(lesson),
      clock: () => DateTime.utc(2026, 12, 16, 9),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() {
    sent = [];
    service = FakeCourseService();
  });

  test('asks for the due cards only, ten at most', () async {
    service.due = [_due(1)];
    await review().start();
    expect(service.reviewCalls.single, {'native': 'en', 'learning': 'it', 'due_only': true, 'max_n': 10});
  });

  test('nothing due: a quiet empty stage, nothing sent', () async {
    final controller = review();
    await controller.start();
    expect(controller.stage, CourseReviewStage.empty);
    expect(await controller.finish(), isFalse);
    expect(sent, isEmpty);
  });

  test('cards without a question are left out; a rule-first card is asked as a question', () async {
    service.due = [_due(1, question: false), _due(2, face: 'rule')];
    final controller = review();
    await controller.start();
    expect(controller.total, 1);
    expect(controller.card.card?.id, 2);
    expect(controller.card.stage, TheoryCardStage.question);
  });

  test('card by card, then ONE learned lesson with every answer', () async {
    service.due = [_due(1), _due(2)];
    final controller = review();
    await controller.start();
    expect(controller.stage, CourseReviewStage.card);
    expect(controller.index, 0);

    await controller.card.answer(TheoryResult.success);
    controller.next();
    expect(controller.index, 1);
    expect(controller.card.card?.id, 2);
    await controller.card.answer(TheoryResult.fail);
    controller.next();
    expect(controller.stage, CourseReviewStage.done);
    await controller.finished;

    final lesson = sent.single;
    expect(lesson.kind, 'learned');
    expect(lesson.userId, 7);
    expect(lesson.nativeLanguage, 'en');
    expect(lesson.exercises, isEmpty);
    expect([for (final item in lesson.theoryExercises) item['theory_card_id']], [1, 2]);
    expect([for (final item in lesson.theoryExercises) item['result']], ['success', 'fail']);
    expect(lesson.theoryExercises.first['exercise_type'], 'theory_question');

    expect(await controller.finish(), isTrue, reason: 'finishing twice sends once');
    expect(sent, hasLength(1));
  });

  test('leaving early sends what was answered', () async {
    service.due = [_due(1), _due(2), _due(3)];
    final controller = review();
    await controller.start();
    await controller.card.answer(TheoryResult.hint);
    expect(await controller.finish(), isTrue);
    expect(sent.single.theoryExercises.single['result'], 'hint');
  });

  test('signed out: nothing is sent', () async {
    service.due = [_due(1)];
    final controller = review(userId: null);
    await controller.start();
    await controller.card.answer(TheoryResult.success);
    expect(await controller.finish(), isFalse);
    expect(sent, isEmpty);
  });

  test('a failed load can be retried', () async {
    service.reviewError = NetworkException('offline');
    final controller = review();
    await controller.start();
    expect(controller.stage, CourseReviewStage.failed);
    service
      ..reviewError = null
      ..due = [_due(1)];
    await controller.start();
    expect(controller.stage, CourseReviewStage.card);
  });
}
