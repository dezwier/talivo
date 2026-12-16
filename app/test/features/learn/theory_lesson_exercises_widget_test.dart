import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/theory_question_exercise_widget.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import '../../support/pump_app.dart';
import '../course/theory_card_fixtures.dart';

ValueKey<String> _key(String name) => ValueKey<String>(name);

/// The carousel of a lesson on [exercises], tracked by a real [LearnLessonController].
class _Lesson extends StatefulWidget {
  const _Lesson({required this.exercises, required this.lessons, required this.onFinish, this.scenario});

  final List<Exercise> exercises;
  final LearnLessonController lessons;
  final VoidCallback onFinish;
  final LessonScenario? scenario;

  @override
  State<_Lesson> createState() => _LessonState();
}

class _LessonState extends State<_Lesson> {
  int index = 0;

  @override
  Widget build(BuildContext context) => ExerciseCarouselWidget(
        exercises: widget.exercises,
        currentIndex: index,
        lessonScenario: widget.scenario,
        onNext: () => setState(() => index++),
        onPrevious: () => setState(() => index--),
        onFinish: widget.onFinish,
        onExerciseStart: widget.lessons.startExerciseTracking,
        onExerciseComplete: widget.lessons.completeExerciseTracking,
      );
}

void main() {
  late LearnLessonController lessons;
  late int finished;

  setUp(() {
    lessons = LearnLessonController();
    finished = 0;
    AnswerSounds.debugOnPlay = (_) {};
  });
  tearDown(() {
    AnswerSounds.debugOnPlay = null;
    lessons.dispose();
  });

  Future<void> pumpLesson(WidgetTester tester, List<Exercise> exercises, {LessonScenario? scenario}) async {
    await pumpLocalizedApp(
      tester,
      _Lesson(exercises: exercises, lessons: lessons, onFinish: () => finished++, scenario: scenario),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapCorner(WidgetTester tester) async {
    final rect = tester.getRect(find.byKey(_key(TheoryFlipCard.cardKey)));
    await tester.tapAt(rect.topRight + const Offset(-12, 8));
    await tester.pumpAndSettle();
  }

  testWidgets('a new card is discovered with the shared Next, then asked; both are recorded', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([ruleFirstCard()], discover: true));

    expect(find.text('lo before z'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
    expect(find.textContaining('Grammar card (1/2)'), findsOneWidget, reason: 'the header names it in the app language');
    expect(lessons.theoryAnswers, isEmpty);
    await tap(tester, find.text('Next'));

    final discovery = lessons.theoryAnswers.single;
    expect(discovery.exerciseType, TheoryExerciseType.discovery);
    expect(discovery.result, TheoryResult.success);

    // The question exercise starts on the question.
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
    expect(find.textContaining('Grammar question (2/2)'), findsOneWidget);
    FilledButton questionNext() => tester.widget<FilledButton>(find.descendant(
        of: find.byKey(_key(TheoryQuestionExerciseWidget.nextKey)), matching: find.bySubtype<FilledButton>()));
    expect(questionNext().onPressed, isNull, reason: 'Next works once the question is answered');
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    expect(lessons.theoryAnswers.last.exerciseType, TheoryExerciseType.question);
    expect(lessons.theoryAnswers.last.result, TheoryResult.success);
    expect(lessons.exercisePerformances, isEmpty);
    expect(questionNext().onPressed, isNotNull);

    await tap(tester, find.text('Next'));
    expect(finished, 1);
    expect(lessons.theoryAnswers, hasLength(2));
  });

  testWidgets('a wrong try fails the question', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([questionFirstCard()], discover: false));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('a'))));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    expect(lessons.theoryAnswers.single.result, TheoryResult.fail);
  });

  testWidgets('the question card does not turn to its rule before the answer; then it does', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([questionFirstCard()], discover: false));
    await tapCorner(tester);
    expect(find.text('il, lo or l before a noun'), findsNothing);
    await tester.drag(find.byKey(_key(TheoryFlipCard.cardKey)), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.text('il, lo or l before a noun'), findsNothing);
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    expect(lessons.theoryAnswers.single.result, TheoryResult.success);
    await tapCorner(tester);
    expect(find.text('il, lo or l before a noun'), findsOneWidget);
  });

  testWidgets('a new card\'s discovery still turns to its examples and back', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([ruleFirstCard()], discover: true));
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsNothing);
    await tapCorner(tester);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsOneWidget);
    await tapCorner(tester);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsNothing);
  });

  testWidgets('turning the card after answering changes nothing', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([questionFirstCard()], discover: false));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    await tapCorner(tester);
    await tapCorner(tester);
    expect(lessons.theoryAnswers.single.result, TheoryResult.success);
    expect(find.byKey(_key(TheoryQuestionView.explainKey)), findsOneWidget);
  });

  testWidgets('in a practice lesson the question offers Finish lesson where its Next comes, then its Next',
      (tester) async {
    await pumpLesson(
      tester,
      theoryLessonExercises([questionFirstCard(), questionFirstCard(id: 13)], discover: false),
      scenario: LessonScenario.practiceCards,
    );
    final finish = find.byKey(_key(TheoryQuestionExerciseWidget.finishKey));
    expect(finish, findsOneWidget);
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget, reason: 'one Finish, not the carousel one over it');
    final cardBefore = tester.getRect(find.byKey(_key(TheoryFlipCard.cardKey)));

    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    expect(finish, findsNothing);
    expect(find.descendant(of: find.byKey(_key(TheoryQuestionExerciseWidget.nextKey)), matching: find.text('Next')),
        findsOneWidget);
    expect(tester.getRect(find.byKey(_key(TheoryFlipCard.cardKey))), cardBefore);

    await tap(tester, find.text('Next'));
    await tap(tester, find.byKey(_key(TheoryQuestionExerciseWidget.finishKey)));
    expect(finished, 1, reason: 'the practice ends early, with what was answered');
    expect(lessons.theoryAnswers, hasLength(1));
  });

  testWidgets('outside practice a question offers no Finish', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([questionFirstCard()], discover: false),
        scenario: LessonScenario.reviewCards);
    expect(find.byKey(_key(TheoryQuestionExerciseWidget.finishKey)), findsNothing);
    expect(find.byIcon(Icons.flag_rounded), findsNothing);
  });

  testWidgets('going back to an answered question does not record it twice', (tester) async {
    await pumpLesson(tester, theoryLessonExercises([ruleFirstCard()], discover: true));
    await tap(tester, find.text('Next'));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    await tap(tester, find.byTooltip('Previous'));
    await tap(tester, find.text('Next'));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('a'))));
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    expect([for (final a in lessons.theoryAnswers) (a.exerciseType, a.result)], [
      (TheoryExerciseType.discovery, TheoryResult.success),
      (TheoryExerciseType.question, TheoryResult.success),
    ]);
  });

  testWidgets('a card is as tall in its discovery as in its question, before and after answering, image or not',
      (tester) async {
    final withImage = TheoryCard.fromJson(ruleFirstJson(imageUrl: 'https://media.example/x.png'));
    await pumpLesson(tester, [
      ...theoryLessonExercises([withImage], discover: true),
      ...theoryLessonExercises([questionFirstCard()], discover: true),
    ]);
    Size size() => tester.getSize(find.byKey(_key(TheoryFlipCard.cardKey)));
    final sizes = <Size>[size()];
    await tap(tester, find.text('Next'));
    sizes.add(size()); // discovery without image
    await tap(tester, find.text('Next'));
    sizes.add(size()); // question
    await tap(tester, find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    sizes.add(size()); // answered, explanation shown
    expect(sizes.toSet(), hasLength(1), reason: '$sizes');
  });
}
