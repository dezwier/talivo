import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_level_path_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_background.dart';
import '../../../support/pump_app.dart';
import '../course_fakes.dart';

/// No picture from the photo assets the art replaced.
final noPhoto = find.byWidgetPredicate((widget) => widget is Image && widget.image is AssetImage);

void main() {
  test('each level its own seed and palette; unknown levels draw A1', () {
    final levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
    final backdrops = [for (final cefr in levels) CourseGoosePathBackground.backdropFor(cefr)];
    expect({for (final (seed, _) in backdrops) seed}, hasLength(6));
    expect({for (final (_, palette) in backdrops) palette}, hasLength(6));
    expect(CourseGoosePathBackground.backdropFor(null), backdrops.first);
    expect(CourseGoosePathBackground.backdropFor('x'), backdrops.first);
  });

  test('as faint as the photo was; in dark mode a light ground fainter than a dark one', () {
    final palettes = [for (final cefr in ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']) CourseGoosePathBackground.backdropFor(cefr).$2];
    for (final palette in palettes) {
      expect(CourseGoosePathBackground.defaultOpacity(palette, dark: false), closeTo(0.26, 0.001));
      expect(CourseGoosePathBackground.defaultOpacity(palette, dark: true), inInclusiveRange(0.1, 0.38));
    }
    final b2 = CourseGoosePathBackground.defaultOpacity(palettes[3], dark: true); // navy
    final c2 = CourseGoosePathBackground.defaultOpacity(palettes[5], dark: true); // sand
    expect(b2, 0.38);
    expect(c2, lessThan(b2 / 2));
  });

  testWidgets('a long A1 path: the backdrop runs its whole length, under the board, no photo', (tester) async {
    final levels = courseBoardLevels(courseBoard(a1LikeSteps()));
    await pumpLocalizedApp(
      tester,
      CourseLevelPathCard(
        levels: levels,
        path: CoursePath.of(levels),
        selectedCefr: 'A1',
        onSelectedCefr: (_) {},
        onOpen: (_) {},
      ),
      scrollable: true,
      size: const Size(400, 900),
    );
    await tester.pumpAndSettle();

    final background = find.byType(CourseGoosePathBackground).first;
    expect(tester.widget<CourseGoosePathBackground>(background).cefr, 'A1');
    final art = find.descendant(of: background, matching: find.byType(AvatarStyleBackdrop));
    expect(art, findsOneWidget);
    final (seed, palette) = CourseGoosePathBackground.backdropFor('A1');
    expect(tester.widget<AvatarStyleBackdrop>(art).seed, seed);
    expect(tester.widget<AvatarStyleBackdrop>(art).palette, palette);

    final board = tester.getRect(find.byType(CourseGooseBoard).first);
    expect(board.height, greaterThan(4 * board.width), reason: 'a long level');
    final artRect = tester.getRect(art);
    expect(artRect.top, lessThanOrEqualTo(board.top));
    expect(artRect.bottom, closeTo(board.bottom, 1));
    expect(noPhoto, findsNothing);
  });

  testWidgets('the loading path draws the same backdrop', (tester) async {
    await pumpLocalizedApp(tester, ListView(children: const [CourseLoadingPlaceholder()]));
    await tester.pump();

    expect(
      find.descendant(of: find.byType(CourseGoosePathBackground), matching: find.byType(AvatarStyleBackdrop)),
      findsOneWidget,
    );
    expect(noPhoto, findsNothing);
  });
}
