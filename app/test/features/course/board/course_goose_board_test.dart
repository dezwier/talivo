import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import '../../../support/pump_app.dart';

CourseStep _step(
  int id, {
  String category = 'morphology',
  bool hasCard = true,
  bool inDeck = false,
  int bin = 0,
  bool due = false,
  bool graduated = false,
  bool practiced = false,
  String title = '',
}) =>
    CourseStep(
      id: id,
      name: '$category.article.point_$id',
      category: category,
      cefr: 'A1',
      step: id,
      title: title.isEmpty ? 'Card $id' : title,
      hasCard: hasCard,
      inDeck: inDeck,
      leitnerBin: bin,
      due: due,
      graduated: graduated,
      practiced: practiced,
    );

CoursePath _path(List<CourseStep> steps) =>
    CoursePath.of(courseBoardLevels(CourseBoard(nativeLanguage: 'en', learningLanguage: 'it', steps: steps)));

/// The board of [path]'s A1, as the path card shows it.
Future<void> _pump(
  WidgetTester tester,
  CoursePath path, {
  ValueChanged<CourseStop>? onOpen,
  VoidCallback? onContinue,
}) async {
  await pumpLocalizedApp(
    tester,
    AppSnackbarHost(
      child: SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: CourseGooseBoard(
            stops: path.stopsOf('A1'),
            cefr: 'A1',
            hereStopKey: path.current?.key,
            newCount: path.newCardIds.length,
            practiceCount: path.practiceCardIds.length,
            isLocked: path.isLocked,
            onOpen: onOpen ?? (_) {},
            onContinue: onContinue,
          ),
        ),
      ),
    ),
    size: const Size(400, 1400),
  );
  await tester.pumpAndSettle();
}

/// The colours of stop [key]'s token.
List<Color> _disc(WidgetTester tester, String key) {
  final box = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byKey(ValueKey(CourseGooseStep.stepKey(key))), matching: find.byType(AnimatedContainer)));
  return ((box.decoration! as BoxDecoration).gradient! as LinearGradient).colors;
}

Finder _stop(String key) => find.byKey(ValueKey(CourseGooseStep.stepKey(key)));

void main() {
  test('step states follow the board flags', () {
    expect(courseStepState(_step(1, hasCard: false)), CourseStepState.comingSoon);
    expect(courseStepState(_step(1)), CourseStepState.fresh);
    expect(courseStepState(_step(1, inDeck: true, bin: 2)), CourseStepState.inDeck);
    expect(courseStepState(_step(1, inDeck: true, bin: 2, due: true)), CourseStepState.due);
    expect(courseStepState(_step(1, inDeck: true, graduated: true)), CourseStepState.graduated);
    expect(courseStepState(_step(1, inDeck: true, bin: 8, graduated: true, due: true)), CourseStepState.due,
        reason: 'the server keeps graduated cards due for review');
  });

  test('a graduated card that is due counts as due', () {
    const board = CourseBoard(
      nativeLanguage: 'en',
      learningLanguage: 'it',
      hasGeneration: true,
      steps: [
        CourseStep(id: 1, cefr: 'A1', step: 1, hasCard: true, inDeck: true, leitnerBin: 8, graduated: true, due: true),
        CourseStep(id: 2, cefr: 'A1', step: 2, hasCard: true, inDeck: true, leitnerBin: 8, graduated: true),
      ],
    );
    expect(CourseLessonCounts.of(courseBoardLevels(board)).dueCount, 1);
    expect(courseBoardLevels(board).single.isComplete, isTrue);
  });

  test('levels group squares by CEFR in course order; next square and due count', () {
    const board = CourseBoard(
      nativeLanguage: 'en',
      learningLanguage: 'it',
      hasGeneration: true,
      steps: [
        CourseStep(id: 9, cefr: 'A2', step: 1, hasCard: true),
        CourseStep(id: 2, cefr: 'A1', step: 2, hasCard: true, inDeck: true, due: true),
        CourseStep(id: 1, cefr: 'a1', step: 1, hasCard: true, inDeck: true),
        CourseStep(id: 3, cefr: 'A1', step: 3, hasCard: false),
      ],
    );
    final levels = courseBoardLevels(board);
    expect([for (final level in levels) level.cefr], ['A1', 'A2']);
    expect([for (final step in levels.first.steps) step.id], [1, 2, 3]);
    expect(courseNextStep(levels)?.id, 9);
    expect(courseCurrentLevel(levels), 'A2');
    expect(CourseLessonCounts.of(courseBoardLevels(board)).dueCount, 1);
  });

  /// Three cards of [category] from id [from], the first [added] of them in the deck.
  List<CourseStep> three(String category, int from, {int added = 0, int practiced = 0, bool made = true}) => [
        for (var i = 0; i < 3; i++)
          _step(from + i,
              category: category, hasCard: made, inDeck: i < added, bin: i < added ? 1 : 0, practiced: i < practiced),
      ];

  testWidgets('stops, not cards: a name, an icon and progress per stop; practice with the shuffle', (tester) async {
    final path = _path([
      ...three('phonology', 1, added: 3, practiced: 1)
          .map((s) => s.id == 2 ? _step(2, category: 'phonology', inDeck: true, bin: 1, due: true) : s),
      ...three('morphology', 4, added: 1),
      ...three('syntax', 7, made: false),
    ]);
    final stops = path.stopsOf('A1');
    expect(stops.map((stop) => stop.isPractice), [false, false, false, true]);
    await _pump(tester, path);

    expect(find.text('Sounds'), findsOneWidget);
    expect(find.text('Forms'), findsNWidgets(2), reason: 'the stop and its Next chip');
    expect(find.text('Sentences'), findsOneWidget);
    expect(find.text('Practice'), findsOneWidget);
    expect(find.text('Card 1'), findsNothing, reason: 'cards are in the stop, not on the board');
    expect(find.byKey(ValueKey(CourseGooseStep.progressKey(stops[0].key))), findsOneWidget);
    expect(find.text('3/3'), findsOneWidget, reason: 'sounds: all added');
    expect(find.text('1/3'), findsOneWidget, reason: 'forms: one of three added');
    expect(find.text('0/3'), findsOneWidget, reason: 'sentences: coming soon');
    expect(find.text('1/6'), findsOneWidget, reason: 'practice: one practised of six made');
    expect(find.byKey(ValueKey(CourseGooseStep.dueKey(stops[0].key))), findsOneWidget);
    expect(find.descendant(of: _stop(stops[0].key), matching: find.byIcon(Icons.graphic_eq_rounded)), findsOneWidget);
    expect(find.descendant(of: _stop(stops[3].key), matching: find.byIcon(Icons.shuffle_rounded)), findsOneWidget);
    // The stop to go to next has the "Next" chip.
    expect(find.byKey(const ValueKey(CourseGooseStep.continueKey)), findsOneWidget);
    expect(find.text('NEXT'), findsOneWidget);
    expect(find.text('2 new cards'), findsOneWidget);
  });

  testWidgets('a split category is numbered; a done stop has its check', (tester) async {
    final path = _path([for (var id = 1; id <= 13; id++) _step(id, inDeck: id <= 7, bin: id <= 7 ? 1 : 0)]);
    final stops = path.stopsOf('A1');
    await _pump(tester, path);
    expect(find.text('Forms 1'), findsOneWidget);
    expect(find.text('Forms 2'), findsNWidgets(2), reason: 'the stop and its Next chip');
    expect(find.descendant(of: _stop(stops[0].key), matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    expect(find.descendant(of: _stop(stops[1].key), matching: find.byIcon(Icons.check_rounded)), findsNothing);
  });

  testWidgets('tapping a stop or its name opens it; a stop after the current one is locked and says so',
      (tester) async {
    final opened = <String>[];
    final path = _path([...three('morphology', 1, added: 3), ...three('syntax', 4), ...three('phonology', 7)]);
    final stops = path.stopsOf('A1');
    expect(path.current, same(stops[1]));
    await _pump(tester, path, onOpen: (stop) => opened.add(stop.key));

    await tester.tap(_stop(stops[0].key));
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.labelKey(stops[1].key))));
    await tester.pump();
    expect(opened, [stops[0].key, stops[1].key]);

    for (final locked in [stops[2], stops[3]]) {
      await tester.tap(_stop(locked.key));
      await tester.pump();
      expect(opened, hasLength(2), reason: '${locked.key} is locked');
      expect(find.text('Finish the stops before this one first.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }
    expect(_disc(tester, stops[2].key), isNot(contains(kCourseGooseCurrentGold)));
  });

  testWidgets('the practice stop after done learn stops is the next one, in blue; the stop after it is locked',
      (tester) async {
    var continued = 0;
    final opened = <String>[];
    final path = _path([
      ...three('morphology', 1, added: 3),
      ...three('syntax', 4, added: 3),
      ...three('phonology', 7, added: 3),
      ...three('pragmatics', 10),
      ...three('lexicon_semantics', 13),
    ]);
    final all = path.stopsOf('A1');
    expect(all.map((stop) => stop.isPractice), [false, false, false, true, false, false, true]);
    final stops = all.sublist(1);
    await _pump(tester, path, onOpen: (stop) => opened.add(stop.key), onContinue: () => continued++);

    expect(find.text('Practice'), findsNWidgets(3), reason: 'two practice stops and the Next chip');
    expect(find.text('3 cards to practice'), findsOneWidget, reason: 'its first lesson: 9 = 3 + 3 + 3');
    expect(_disc(tester, stops[2].key), contains(LearnHubActionButton.practiceTint));
    await tester.tap(find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    expect(continued, 1);
    await tester.tap(_stop(stops[2].key));
    await tester.pump();
    expect(opened, [stops[2].key]);
    await tester.tap(_stop(stops[3].key));
    await tester.pump();
    expect(opened, hasLength(1), reason: 'the learn stop after the practice waits for it');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('a practice stop whose cards were all practised is gold with its check', (tester) async {
    final done = _path([...three('morphology', 1, added: 3, practiced: 3), ...three('syntax', 4, added: 3, practiced: 3)]);
    final stops = done.stopsOf('A1');
    await _pump(tester, done);
    expect(find.descendant(of: _stop(stops[2].key), matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
    expect(find.text('6/6'), findsOneWidget);
    expect(_disc(tester, stops[2].key), contains(kCourseGooseCurrentGold));
    expect(_disc(tester, stops[2].key), isNot(contains(LearnHubActionButton.practiceTint)));
  });
}
