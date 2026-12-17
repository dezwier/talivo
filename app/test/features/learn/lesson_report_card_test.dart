import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_ui/lfd_ui.dart' show TurnableCard;

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_flip_tile.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_tile_grid.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';

import '../../support/exercise_fixtures.dart';
import '../course/theory_card_fixtures.dart';
import '../../support/pump_app.dart';

/// A scored exercise on a card; the lemmas carry their concept id, as the
/// lesson API sends them.
Exercise _exercise(String id, int conceptId, String term) {
  final concept =
      conceptFixture(id: conceptId, learningTerm: term, nativeTerm: '$term-en');
  for (final side in ['learning_lemma', 'native_lemma']) {
    (concept[side] as Map<String, dynamic>)['concept_id'] = conceptId;
  }
  return Exercise(id: id, type: ExerciseType.matchInfoImage, concept: concept);
}

ExercisePerformance _perf(Exercise e, ExerciseOutcome outcome) {
  final t = DateTime(2026, 1, 1);
  return ExercisePerformance(
    exerciseId: e.id,
    conceptId: e.concept['concept_id'],
    exerciseType: e.type,
    startTime: t,
    endTime: t.add(const Duration(seconds: 5)),
    outcome: outcome,
  );
}

Future<void> _pump(
  WidgetTester tester,
  List<Exercise> exercises,
  List<ExercisePerformance> performances, {
  List<TheoryAnswer> theoryAnswers = const [],
}) {
  return pumpLocalizedApp(
    tester,
    LessonReportCardWidget(
      performances: performances,
      exercises: exercises,
      theoryAnswers: theoryAnswers,
      nativeLanguageCode: 'en',
      learningLanguageCode: 'es',
      onDone: () {},
    ),
    size: const Size(500, 4000),
    scaffold: false,
    providers: conceptCardProviders(),
  );
}

List<int> _gridConceptIds(WidgetTester tester, int gridIndex) => tester
    .widgetList<DiscoverySummaryTileGrid>(find.byType(DiscoverySummaryTileGrid))
    .elementAt(gridIndex)
    .items
    .map((i) => i.conceptId)
    .toList();

void main() {
  final a1 = _exercise('a1', 1, 'perro');
  final a2 = _exercise('a2', 1, 'perro');
  final b = _exercise('b', 2, 'gato');
  final c = _exercise('c', 3, 'casa');
  final d = _exercise('d', 4, 'mesa');
  final exercises = [a1, a2, b, c, d];

  testWidgets('score counts correct exercises; mistakes and hints go to Review',
      (tester) async {
    await _pump(tester, exercises, [
      _perf(a1, ExerciseOutcome.succeeded),
      _perf(b, ExerciseOutcome.failed),
      _perf(c, ExerciseOutcome.succeeded),
      _perf(a2, ExerciseOutcome.neededHints),
      _perf(d, ExerciseOutcome.succeeded),
    ]);

    expect(find.text('3/5'), findsOneWidget);
    expect(find.text('exercises correct'), findsOneWidget);
    expect(find.text('Total exercises: '), findsNothing);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Others'), findsOneWidget);

    // A card with any mistake or hint is under Review, once, in lesson order.
    expect(_gridConceptIds(tester, 0), [1, 2]);
    expect(_gridConceptIds(tester, 1), [3, 4]);
    expect(find.byType(DiscoverySummaryFlipTile), findsNWidgets(4));

    // Two tiles per row.
    final first =
        tester.getTopLeft(find.byType(DiscoverySummaryFlipTile).at(0));
    final second =
        tester.getTopLeft(find.byType(DiscoverySummaryFlipTile).at(1));
    expect(first.dy, second.dy);
    expect(second.dx, greaterThan(first.dx));

    // The native word is in front, to recall the word before turning the tile.
    final turnable = tester.widget<TurnableCard>(find.descendant(
      of: find.byType(DiscoverySummaryFlipTile).first,
      matching: find.byType(TurnableCard),
    ));
    expect(turnable.front.key, DiscoverySummaryFlipTile.faceKey('en'));
    expect(turnable.back.key, DiscoverySummaryFlipTile.faceKey('es'));

    // The page's scroll view is the only one around a tile: a turning tile is
    // clipped to the nearest one, and the grid's would cut it off.
    expect(
      find.ancestor(
        of: find.byType(DiscoverySummaryFlipTile).first,
        matching: find.byType(Scrollable),
      ),
      findsOneWidget,
    );
  });

  testWidgets('with no mistakes or hints the correct cards are under Review',
      (tester) async {
    await _pump(tester, exercises, [
      _perf(a1, ExerciseOutcome.succeeded),
      _perf(b, ExerciseOutcome.succeeded),
    ]);

    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Others'), findsNothing);
    expect(find.byType(DiscoverySummaryTileGrid), findsOneWidget);
    expect(_gridConceptIds(tester, 0), [1, 2]);
  });

  group('theory cards', () {
    TheoryCard card(int id, String title) => TheoryCard.fromJson({
          ...ruleFirstJson(),
          'id': id,
          'content': {'title': title, 'rule': 'A rule.'},
        });
    final lo = card(11, 'lo before z');
    final gli = card(12, 'gli before vowels');
    final theory = theoryLessonExercises([lo, gli], discover: true);

    TheoryAnswer answer(
            TheoryCard c, TheoryExerciseType type, TheoryResult result) =>
        TheoryAnswer(
          cardId: c.id,
          questionId: type == TheoryExerciseType.question ? 31 : null,
          exerciseType: type,
          result: result,
          startTime: DateTime.utc(2026, 12, 16),
          endTime: DateTime.utc(2026, 12, 16, 0, 1),
        );

    testWidgets(
        'a theory lesson lists its cards by title; only questions count in the score',
        (tester) async {
      await _pump(tester, theory, const [], theoryAnswers: [
        answer(lo, TheoryExerciseType.discovery, TheoryResult.success),
        answer(gli, TheoryExerciseType.discovery, TheoryResult.success),
        answer(lo, TheoryExerciseType.question, TheoryResult.success),
        answer(gli, TheoryExerciseType.question, TheoryResult.hint),
      ]);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.byType(DiscoverySummaryTileGrid), findsNothing);
      expect(find.text('Review'), findsOneWidget);
      expect(find.text('Others'), findsOneWidget);
      // The hinted card is under Review, the right one under Others.
      expect(
        tester.getTopLeft(find.text('gli before vowels')).dy,
        lessThan(tester.getTopLeft(find.text('Others')).dy),
      );
      expect(
        tester.getTopLeft(find.text('lo before z')).dy,
        greaterThan(tester.getTopLeft(find.text('Others')).dy),
      );
    });

    testWidgets('word cards and theory cards share the report', (tester) async {
      await _pump(
        tester,
        [...exercises, ...theory],
        [_perf(a1, ExerciseOutcome.succeeded)],
        theoryAnswers: [
          answer(lo, TheoryExerciseType.question, TheoryResult.success)
        ],
      );
      expect(find.text('2/2'), findsOneWidget);
      expect(_gridConceptIds(tester, 0), [1]);
      expect(find.text('lo before z'), findsOneWidget);
      expect(find.text('Others'), findsNothing);
    });
  });
}
