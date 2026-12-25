import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';

import '../../support/exercise_fixtures.dart';
import '../../support/pump_app.dart';

/// A match or scaffold answered right shows the lesson's Next at once, and only
/// that tap moves on: nothing waits for the word's audio (some languages have none).
void main() {
  setUp(() => AnswerSounds.debugOnPlay = (_) {});
  tearDown(() => AnswerSounds.debugOnPlay = null);

  Map<String, dynamic> house() => conceptFixture(
        id: 1,
        learningTerm: 'la casa',
        description: 'the building where you live',
        nativeTerm: 'the house',
        imagePath: 'https://example.test/casa.png',
      );
  Map<String, dynamic> car() => conceptFixture(
        id: 2,
        learningTerm: 'el coche',
        description: 'the vehicle you drive',
        nativeTerm: 'the car',
        imagePath: 'https://example.test/coche.png',
      );

  Future<_Moves> pumpLesson(WidgetTester tester, List<Exercise> exercises) async {
    final moves = _Moves();
    await pumpLocalizedApp(
      tester,
      _Lesson(exercises: exercises, moves: moves),
      size: const Size(800, 2200),
      providers: conceptCardProviders(),
    );
    await tester.pump();
    return moves;
  }

  Finder gridImage(int index) => find
      .descendant(of: find.byType(GridView), matching: find.byType(GestureDetector))
      .at(index);

  testWidgets('a match answered right shows Next at once and waits for it', (tester) async {
    final moves = await pumpLesson(tester, [
      matchExerciseFixture(type: ExerciseType.matchInfoImage, target: house(), options: [house(), car()]),
      matchExerciseFixture(type: ExerciseType.matchInfoImage, target: car(), options: [house(), car()], id: 'ex-2'),
    ]);
    expect(find.text('Next'), findsNothing);

    // Wrong first: no Next, the learner tries again.
    await tester.tap(gridImage(1));
    await tester.pump();
    expect(find.text('Next'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1600));

    await tester.tap(gridImage(0));
    await tester.pump();
    expect(find.text('Next'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(moves.index, 0, reason: 'nothing moves on by itself');

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(moves.index, 1);
    expect(find.text('Next'), findsNothing, reason: 'the next exercise is not answered yet');
  });

  testWidgets('a scaffold built right shows Finish on the last exercise', (tester) async {
    final moves = await pumpLesson(tester, [
      Exercise(id: 'scaffold-1', type: ExerciseType.scaffoldFromImage, concept: house()),
    ]);
    expect(find.text('Finish'), findsNothing);

    await tester.tap(find.text('la'));
    await tester.pump();
    await tester.tap(find.text('casa'));
    await tester.pump();
    expect(find.text('Finish'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(moves.finished, 0);

    await tester.tap(find.text('Finish'));
    await tester.pump();
    expect(moves.finished, 1);
  });
}

class _Moves {
  int index = 0;
  int finished = 0;
}

class _Lesson extends StatefulWidget {
  const _Lesson({required this.exercises, required this.moves});

  final List<Exercise> exercises;
  final _Moves moves;

  @override
  State<_Lesson> createState() => _LessonState();
}

class _LessonState extends State<_Lesson> {
  @override
  Widget build(BuildContext context) => ExerciseCarouselWidget(
        exercises: widget.exercises,
        currentIndex: widget.moves.index,
        onNext: () => setState(() => widget.moves.index++),
        onPrevious: () => setState(() => widget.moves.index--),
        onFinish: () => widget.moves.finished++,
      );
}
