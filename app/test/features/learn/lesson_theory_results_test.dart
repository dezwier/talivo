import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_results_helper.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../course/theory_card_fixtures.dart';

TheoryAnswer _answer(int cardId, {TheoryResult result = TheoryResult.success}) => TheoryAnswer(
      cardId: cardId,
      questionId: 40 + cardId,
      exerciseType: TheoryExerciseType.question,
      result: result,
      startTime: DateTime.utc(2026, 12, 16, 9),
      endTime: DateTime.utc(2026, 12, 16, 9, 1),
    );

Exercise _swipe() => const Exercise(
      id: 'match-1',
      type: ExerciseType.matchInfoImage,
      concept: {
        'id': 5,
        'term': 'cat',
        'learning_lemma': {'id': 51, 'script_id': 1, 'translation': 'gatto', 'language_code': 'it'},
      },
    );

void main() {
  final original = LessonService.send;
  late List<PendingLesson> sent;
  late AuthProvider auth;
  late LearnLessonController lessons;

  LessonResultsHelper helper({String kind = 'learned'}) =>
      LessonResultsHelper(auth, lessons, () => kind, nativeLanguage: () => 'en');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
    lessons = LearnLessonController();
  });
  tearDown(() {
    LessonService.send = original;
    lessons.dispose();
    auth.dispose();
  });

  test('a lesson with theory answers only is kept and sent, with its native language', () async {
    final results = helper();
    lessons.addTheoryAnswer(_answer(3, result: TheoryResult.hint));
    expect(lessons.lessonId, isNotNull);

    expect(await results.record(), isTrue);
    final lesson = sent.single;
    expect(lesson.id, lessons.lessonId);
    expect(lesson.kind, 'learned');
    expect(lesson.exercises, isEmpty);
    expect(lesson.theoryExercises.single['theory_card_id'], 3);
    expect(lesson.theoryExercises.single['result'], 'hint');
    expect(lesson.nativeLanguage, 'en');
  });

  test('word answers and theory answers go in the same lesson; practice keeps its kind', () async {
    final results = helper(kind: 'practice');
    final swipe = _swipe();
    lessons.startExerciseTracking(swipe);
    lessons.completeExerciseTracking(swipe, ExerciseOutcome.succeeded);
    lessons.addTheoryAnswer(_answer(4));

    expect(await results.record(), isTrue);
    final lesson = sent.single;
    expect(lesson.kind, 'practice');
    expect(lesson.exercises, hasLength(1));
    expect(lesson.theoryExercises, hasLength(1));
  });

  test('a word-only lesson is sent as before: no native language, no theory', () async {
    final results = helper();
    final swipe = _swipe();
    lessons.startExerciseTracking(swipe);
    lessons.completeExerciseTracking(swipe, ExerciseOutcome.succeeded);

    expect(await results.record(), isTrue);
    expect(sent.single.theoryExercises, isEmpty);
    expect(sent.single.nativeLanguage, isNull);
    expect(LessonService.requestBody(sent.single).containsKey('native_language'), isFalse);
  });

  test('nothing answered: nothing to send', () async {
    expect(await helper().record(), isFalse);
    expect(sent, isEmpty);
  });

  test('clearing the lesson clears its theory answers', () {
    lessons.addTheoryAnswer(_answer(3));
    lessons.clearPerformance();
    expect(lessons.theoryAnswers, isEmpty);
    expect(lessons.lessonId, isNull);
  });

  test('one theory card that throws while parsing never fails the others', () {
    final cards = LearnService.parseTheoryCards([
      {1: 'a key that is not a string'},
      {'id': 4, 'name': 'x', 'content': {'title': 'T'}},
    ]);
    expect(cards.single.id, 4);
  });

  test('a lesson without theory cards finishes straight after its words, as before', () {
    final controller = LearnController(auth, lessonCompletionNotifier: LessonCompletionNotifier());
    addTearDown(controller.dispose);
    expect(controller.theoryCards, isEmpty);
    expect(controller.startTheoryPhase(), isFalse);
    expect(controller.isTheoryPhase, isFalse);
  });

  testWidgets('a single-concept lesson after a workout with theory cards has none', (tester) async {
    final controller = LearnController(auth, lessonCompletionNotifier: LessonCompletionNotifier());
    addTearDown(controller.dispose);
    controller.debugSeedDisplayedWorkoutForTest(
      exercises: [_swipe()],
      theoryCards: [TheoryCard.fromJson(questionFirstJson())],
    );
    expect(controller.theoryCards, hasLength(1));

    await tester.runAsync(() => controller.generateSingleConceptLesson(conceptId: 5));

    expect(controller.theoryCards, isEmpty);
    expect(controller.startTheoryPhase(), isFalse);
  });
}
