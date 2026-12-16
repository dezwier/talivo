import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import '../../../support/pump_app.dart';

void main() {
  testWidgets(
      'landscape card tints avatar-style art and fades it in from the right',
      (tester) async {
    const tint = Color(0xFF97B68A);
    await pumpLocalizedApp(
      tester,
      const CourseHubLandscapeCard(
        tint: tint,
        child: Text('inside'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('inside'), findsOneWidget);
    expect(find.byType(Image), findsNothing, reason: 'no photo');

    final art = tester.widget<AvatarStyleBackdrop>(find.byType(AvatarStyleBackdrop));
    expect(art.seed, 0);

    final filter = tester.widget<ColorFiltered>(find.byType(ColorFiltered));
    expect(
      filter.colorFilter,
      const ColorFilter.mode(tint, BlendMode.color),
    );

    final fade = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((decoration) => decoration.gradient)
        .whereType<LinearGradient>()
        .first;
    expect(fade.begin, Alignment.centerLeft);
    expect(fade.end, Alignment.centerRight);
    expect(fade.colors.first.a, 1.0);
    expect(fade.colors.last.a, closeTo(0.28, 0.01));
  });

  testWidgets('landscape card draws the art of its seed', (tester) async {
    await pumpLocalizedApp(
      tester,
      const CourseHubLandscapeCard(
        tint: Color(0xFFE2D4A0),
        artSeed: 5,
        child: Text('custom'),
      ),
    );
    await tester.pumpAndSettle();

    final art = tester.widget<AvatarStyleBackdrop>(find.byType(AvatarStyleBackdrop));
    expect(art.seed, 5);
  });
}
