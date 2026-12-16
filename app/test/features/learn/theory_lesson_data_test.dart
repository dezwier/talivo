import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _word = {'lemma_id': 1, 'script_id': 1, 'exercise_type': 'swipe_exercise', 'result': 'success'};

PendingLesson _lesson({
  List<Map<String, dynamic>> exercises = const [_word],
  List<Map<String, dynamic>> theory = const [],
  String? native,
}) =>
    PendingLesson(
      id: 'abc',
      userId: 7,
      kind: 'learned',
      exercises: exercises,
      theoryExercises: theory,
      nativeLanguage: native,
      savedAt: DateTime.utc(2026, 12, 16),
    );

void main() {
  final original = LessonService.send;
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LessonService.send = original);

  test('a lesson stored before theory answers existed still loads', () {
    final lesson = PendingLesson.fromJson({
      'id': 'a',
      'user_id': 7,
      'kind': 'learned',
      'exercises': [_word],
      'saved_at': '2026-12-01T00:00:00Z',
    });
    expect(lesson, isNotNull);
    expect(lesson!.theoryExercises, isEmpty);
    expect(lesson.nativeLanguage, isNull);
  });

  test('theory answers and native language survive JSON', () {
    final answer = TheoryAnswer(
      cardId: 3,
      questionId: 9,
      exerciseType: TheoryExerciseType.question,
      result: TheoryResult.hint,
      startTime: DateTime.utc(2026, 12, 16, 1),
      endTime: DateTime.utc(2026, 12, 16, 2),
    ).toJson();
    final back = PendingLesson.fromJson(_lesson(theory: [answer], native: 'en').toJson())!;
    expect(back.theoryExercises, [answer]);
    expect(back.nativeLanguage, 'en');
  });

  test('theory answers go through the outbox store', () async {
    final answer = {'theory_card_id': 3, 'exercise_type': 'theory_discovery'};
    await LessonOutboxStore.put(_lesson(theory: [answer], native: 'en'));
    final waiting = await LessonOutboxStore.pending();
    expect(waiting.single.theoryExercises, [answer]);
  });

  test('a word-only lesson sends the body it always did', () {
    expect(LessonService.requestBody(_lesson()), {
      'user_id': 7,
      'kind': 'learned',
      'client_lesson_id': 'abc',
      'exercises': [_word],
      'user_lemmas': <Object>[],
    });
  });

  test('a theory-only lesson sends empty exercises and its theory_exercises', () {
    final answer = {'theory_card_id': 3, 'theory_question_id': null, 'exercise_type': 'theory_discovery'};
    final body = LessonService.requestBody(_lesson(exercises: const [], theory: [answer], native: 'en'));
    expect(body['exercises'], isEmpty);
    expect(body['theory_exercises'], [answer]);
    expect(body['native_language'], 'en');
  });

  test('a theory-only lesson is sent, an empty one is dropped', () async {
    final sent = <String>[];
    LessonService.send = (lesson) async => sent.add(lesson.id);
    await LessonOutboxStore.put(_lesson(exercises: const [], theory: [
      {'theory_card_id': 3, 'exercise_type': 'theory_discovery'},
    ]));
    expect(await LessonService.sendPending(7), 1);
    expect(sent, ['abc']);

    sent.clear();
    await LessonOutboxStore.put(_lesson(exercises: const []));
    expect(await LessonService.sendPending(7), 0);
    expect(sent, isEmpty);
    expect(await LessonOutboxStore.pending(), isEmpty);
  });

  test('theory is asked for in learned and practice lessons only', () {
    expect(LearnService.wantsTheory('learned'), isTrue);
    expect(LearnService.wantsTheory('practice'), isTrue);
    expect(LearnService.wantsTheory('new'), isFalse);
    expect(LearnService.wantsTheory('all'), isFalse);
    expect(LearnService.wantsTheory(null), isFalse);
  });

  test('theory_cards of a response parse; junk is skipped', () {
    final cards = LearnService.parseTheoryCards([
      {'id': 4, 'name': 'x', 'topic': 't', 'category': 'c', 'cefr': 'A1', 'step': 1, 'content': {'title': 'T'}},
      'junk',
    ]);
    expect(cards.single.id, 4);
    expect(LearnService.parseTheoryCards(null), isEmpty);
  });
}
