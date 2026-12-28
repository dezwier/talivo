import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller_audio_helper.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../course/theory_card_fixtures.dart';

const _word = Exercise(
  id: 'match-1',
  type: ExerciseType.matchInfoImage,
  concept: {
    'id': 5,
    'term': 'cat',
    'learning_lemma': {'id': 51, 'script_id': 1, 'translation': 'gatto', 'language_code': 'it'},
  },
);

void main() {
  late LearnLessonController lessons;
  final exercises = theoryLessonExercises([ruleFirstCard()], discover: true);
  final discovery = exercises[0];
  final question = exercises[1];

  setUp(() => lessons = LearnLessonController());
  tearDown(() => lessons.dispose());

  test('a discovery records a theory_discovery success with its time on screen, no performance', () {
    final before = DateTime.now();
    lessons.startExerciseTracking(discovery);
    lessons.completeExerciseTracking(discovery, ExerciseOutcome.succeeded);
    expect(lessons.exercisePerformances, isEmpty);
    final answer = lessons.theoryAnswers.single;
    expect(answer.exerciseType, TheoryExerciseType.discovery);
    expect(answer.result, TheoryResult.success);
    expect(answer.cardId, 11);
    expect(answer.questionId, isNull);
    expect(answer.startTime.isBefore(before), isFalse);
    expect(answer.endTime.isBefore(answer.startTime), isFalse);
    expect(lessons.lessonId, isNotNull);
    expect(lessons.hasAnswers, isTrue);
  });

  for (final (outcome, result) in [
    (ExerciseOutcome.succeeded, TheoryResult.success),
    (ExerciseOutcome.neededHints, TheoryResult.hint),
    (ExerciseOutcome.failed, TheoryResult.fail),
  ]) {
    test('a question answered ${outcome.name} records theory_question ${result.name}', () {
      lessons.startExerciseTracking(question);
      lessons.completeExerciseTracking(question, outcome);
      expect(lessons.exercisePerformances, isEmpty);
      final answer = lessons.theoryAnswers.single;
      expect(answer.exerciseType, TheoryExerciseType.question);
      expect(answer.questionId, 31);
      expect(answer.result, result);
    });
  }

  test("a theory card's time starts when it was last shown (left with Previous, shown again)", () async {
    lessons.startExerciseTracking(discovery);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final shownAgain = DateTime.now();
    lessons.startExerciseTracking(discovery);
    lessons.completeExerciseTracking(discovery, ExerciseOutcome.succeeded);
    expect(lessons.theoryAnswers.single.startTime.isBefore(shownAgain), isFalse);
  });

  test('an exercise answered again in the same lesson counts once', () {
    lessons.startExerciseTracking(question);
    lessons.completeExerciseTracking(question, ExerciseOutcome.failed);
    lessons.startExerciseTracking(question);
    lessons.completeExerciseTracking(question, ExerciseOutcome.succeeded);
    expect(lessons.theoryAnswers.single.result, TheoryResult.fail);

    lessons.clearPerformance();
    lessons.completeExerciseTracking(question, ExerciseOutcome.succeeded);
    expect(lessons.theoryAnswers.single.result, TheoryResult.success);
  });

  test('word exercises are tracked as before, next to theory answers', () {
    lessons.startExerciseTracking(_word);
    lessons.completeExerciseTracking(_word, ExerciseOutcome.succeeded);
    lessons.completeExerciseTracking(question, ExerciseOutcome.succeeded);
    expect(lessons.exercisePerformances.single.learningLemmaId, 51);
    expect(lessons.theoryAnswers, hasLength(1));
    expect(LessonService.exercisesPayload(lessons.exercisePerformances), [
      containsPair('lemma_id', 51),
    ]);
  });

  test('exercisesPayload ignores theory exercises', () {
    final t = DateTime.utc(2026);
    ExercisePerformance perf(ExerciseType type) => ExercisePerformance(
          exerciseId: type.apiValue,
          conceptId: null,
          exerciseType: type,
          learningLemmaId: 51,
          learningScriptId: 1,
          startTime: t,
          endTime: t,
          outcome: ExerciseOutcome.succeeded,
        );
    expect(
      LessonService.exercisesPayload([perf(ExerciseType.theoryDiscovery), perf(ExerciseType.theoryQuestion)]),
      isEmpty,
    );
    expect(LessonService.exercisesPayload([perf(ExerciseType.matchInfoImage)]), hasLength(1));
  });

  test('lesson audio prefetch passes over theory exercises', () {
    final prefetched = <int>[];
    LearnControllerAudioHelper.prefetchLessonAudioFrom(
      exercises: exercises,
      fromIndex: 0,
      onBackfill: ({required lemmaId, required audioPath}) => prefetched.add(lemmaId),
    );
    expect(LearnControllerAudioHelper.debugLemmaIdsOf(exercises), isEmpty);
    expect(LearnControllerAudioHelper.debugLemmaIdsOf([_word]), [51]);
    expect(prefetched, isEmpty);
  });

  test('lemma audio and concept image backfills leave theory exercises as they are', () {
    final auth = AuthProvider();
    final controller = LearnController(auth, kind: CardKind.words, lessonCompletionNotifier: LessonCompletionNotifier());
    addTearDown(() {
      controller.dispose();
      auth.dispose();
    });
    controller.debugSeedDisplayedWorkoutForTest(exercises: [...exercises, _word], cardMode: 'new');
    controller.backfillLemmaAudioInLesson(lemmaId: 51, audioPath: '/audio/51.mp3');
    controller.backfillConceptImageInLesson(conceptId: 5, imageUrl: '/img/5.png');
    expect(identical(controller.exercises[0], exercises[0]), isTrue);
    expect(identical(controller.exercises[1], exercises[1]), isTrue);
    expect(controller.exercises[1].theoryCard?.id, 11);
    expect(controller.exercises[2].concept['image_url'], '/img/5.png');
    expect((controller.exercises[2].concept['learning_lemma'] as Map)['audio_path'], '/audio/51.mp3');
  });
}
