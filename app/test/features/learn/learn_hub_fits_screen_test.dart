import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_fill_column.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/cards_screen_harness.dart';

Widget _column({required double minHeight}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 300,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: const LearnHubFillColumn(
              flexIndex: 1,
              flexMinHeight: 100,
              flexMaxHeight: 400,
              children: [
                SizedBox(height: 50),
                SizedBox(key: ValueKey('flex')),
                SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('the flex child takes the height the others leave',
      (tester) async {
    await tester.pumpWidget(_column(minHeight: 380));
    expect(tester.getSize(find.byKey(const ValueKey('flex'))).height, 300);
    expect(tester.getTopLeft(find.byKey(const ValueKey('flex'))).dy, 50);
  });

  testWidgets('the flex child keeps its minimum and its maximum',
      (tester) async {
    await tester.pumpWidget(_column(minHeight: 120));
    expect(tester.getSize(find.byKey(const ValueKey('flex'))).height, 100);
    expect(tester.getSize(find.byType(LearnHubFillColumn)).height, 180);

    await tester.pumpWidget(_column(minHeight: 2000));
    expect(tester.getSize(find.byKey(const ValueKey('flex'))).height, 400);
  });

  // Signed out (the harness has no user) the hub also shows the sign-in
  // banner; a signed-in phone has that much more room for the chart.
  for (final size in const [Size(430, 760), Size(430, 932)]) {
    testWidgets(
        'the Learn hub fits a ${size.width.toInt()}x'
        '${size.height.toInt()} screen without scrolling', (tester) async {
      final harness = CardsScreenHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester, learn: true, size: size);

      expect(find.byType(LeitnerDistributionCard), findsOneWidget);
      final list = tester.widget<SingleChildScrollView>(
        find.byKey(const ValueKey<String>('learn-hub-list')),
      );
      expect(list.controller!.position.maxScrollExtent, 0);
    });
  }

  testWidgets('on a tall screen the chart grows to fill it', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester, learn: true, size: const Size(430, 932));

    expect(
      tester.getSize(find.byType(LeitnerDistributionCard)).height,
      greaterThan(348),
    );
  });
}
