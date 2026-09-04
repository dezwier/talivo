import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';

void main() {
  testWidgets('landscape card tints the path image and fades it in from the right',
      (tester) async {
    const tint = Color(0xFF97B68A);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CourseHubLandscapeCard(
            tint: tint,
            child: Text('inside'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('inside'), findsOneWidget);

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect((image.image as AssetImage).assetName, kCoursePathBackground);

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

  testWidgets('landscape card accepts a custom background asset', (tester) async {
    const tint = Color(0xFFE2D4A0);
    const asset = 'assets/images/learn_hub_background.png';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CourseHubLandscapeCard(
            tint: tint,
            imageAsset: asset,
            imageAlignment: Alignment(0, -0.4),
            child: Text('custom'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, asset);
    expect(image.alignment, const Alignment(0, -0.4));
  });
}
