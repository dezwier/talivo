import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_strip.dart';

import '../../../support/pump_app.dart';
import '../course_fakes.dart';

CoursePath _path(int doneCategories, int categories) {
  final steps = [
    for (var c = 0; c < categories; c++)
      for (var i = 0; i < 3; i++)
        courseStep(c * 3 + i + 1,
            category: 'cat$c', inDeck: c < doneCategories, bin: c < doneCategories ? 1 : 0),
  ];
  final levels = courseBoardLevels(courseBoard(steps));
  final path = CoursePath.of(levels);
  _levels[path] = levels;
  return path;
}

/// The levels each path was made of, for its lesson counts.
final _levels = Expando<List<CourseLevel>>();

Future<void> _pump(WidgetTester tester, CoursePath path,
    {VoidCallback? onTap, ValueChanged<CourseLessonKind>? onStart}) async {
  await pumpLocalizedApp(
    tester,
    CoursePathStrip(
      window: courseStripWindow(path)!,
      isLocked: path.isLocked,
      counts: CourseLessonCounts.of(_levels[path]!, path: path),
      onTap: onTap,
      onStart: onStart,
    ),
    size: const Size(390, 400),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the level and the place of the current stop, the stops around it', (tester) async {
    final path = _path(3, 7); // three done, then A1-3 is current, three after it
    await _pump(tester, path);
    final stops = path.stopsOf('A1');
    expect(stops, hasLength(7), reason: 'no practice stops');
    expect(path.current!.key, 'A1-3');
    expect(find.text('A1 · stop 4 of 7'), findsOneWidget);
    for (final stop in stops.sublist(1, 6)) {
      expect(find.byKey(ValueKey(CoursePathStrip.stopKey(stop.key))), findsOneWidget);
    }
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey(stops[0].key))), findsNothing);
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey(stops[6].key))), findsNothing);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final stop in stops.sublist(1, 6)) {
      expect(find.text(courseStopLabel(stop, l10n)), findsWidgets, reason: 'each stop has its name');
    }
  });

  testWidgets('the current stop stands out; a stop after it is locked; a done one has its check', (tester) async {
    final path = _path(3, 7);
    await _pump(tester, path);
    final stops = path.stopsOf('A1');
    Size size(int i) => tester.getSize(find.byKey(ValueKey(CoursePathStrip.stopKey(stops[i].key))));
    expect(size(3).width, greaterThan(size(4).width));
    expect(
        find.descendant(of: find.byKey(ValueKey(CoursePathStrip.stopKey(stops[4].key))), matching: find.byIcon(Icons.lock_rounded)),
        findsOneWidget);
    expect(
        find.descendant(of: find.byKey(ValueKey(CoursePathStrip.stopKey(stops[2].key))), matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
  });

  testWidgets('a tap on a stop or the label opens the board', (tester) async {
    var taps = 0;
    final path = _path(0, 4);
    await _pump(tester, path, onTap: () => taps++);
    await tester.tap(find.byKey(ValueKey(CoursePathStrip.stopKey(path.stopsOf('A1')[2].key))));
    await tester.tap(find.text('A1 · stop 1 of 4'));
    expect(taps, 2);
  });

  testWidgets('one button starts the New lesson of the current stop; the rest of the card opens the board',
      (tester) async {
    var taps = 0;
    var learns = 0;
    await _pump(tester, _path(3, 7), onTap: () => taps++, onStart: (kind) => learns++);
    final learn = find.byKey(const ValueKey(CoursePathStrip.learnKey));
    expect(find.descendant(of: learn, matching: find.text('Learn 3 new')), findsOneWidget);
    await tester.tap(learn);
    await tester.pump();
    expect((learns, taps), (1, 0), reason: 'the button, not the board');
  });

  testWidgets('a finished course: its last stops, none current; New is off and says why', (tester) async {
    var learns = 0;
    final path = _path(7, 7);
    await _pump(tester, path, onStart: (kind) => learns++);
    final stops = path.stopsOf('A1');
    expect(find.text('A1 · stop ${stops.length} of ${stops.length}'), findsOneWidget);
    expect(find.byKey(ValueKey(CoursePathStrip.stopKey(stops.last.key))), findsOneWidget);
    expect(find.text('All cards added'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(CoursePathStrip.learnKey)));
    await tester.pump();
    expect(learns, 0);
  });

  testWidgets('the band: Review and Practice beside the main button once cards are in the deck', (tester) async {
    final started = <CourseLessonKind>[];
    await _pump(tester, _path(3, 7), onStart: started.add);
    await tester.tap(find.byKey(const ValueKey(CoursePathStrip.practiceCellKey)));
    await tester.pump();
    expect(started, [CourseLessonKind.practice]);
    expect(find.byKey(const ValueKey(CoursePathStrip.reviewCellKey)), findsOneWidget);
    expect(find.text('Nothing due'), findsOneWidget);
  });

  testWidgets('a new learner: the main button alone, no band', (tester) async {
    await _pump(tester, _path(0, 4), onStart: (_) {});
    expect(find.byKey(const ValueKey(CoursePathStrip.learnKey)), findsOneWidget);
    expect(find.byKey(const ValueKey(CoursePathStrip.reviewCellKey)), findsNothing);
    expect(find.byKey(const ValueKey(CoursePathStrip.practiceCellKey)), findsNothing);
  });
}
