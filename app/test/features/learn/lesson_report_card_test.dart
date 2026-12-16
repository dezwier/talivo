import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_flip_tile.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_tile_grid.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';

import '../../support/exercise_fixtures.dart';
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
  List<ExercisePerformance> performances,
) {
  return pumpLocalizedApp(
    tester,
    LessonReportCardWidget(
      performances: performances,
      exercises: exercises,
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
}
