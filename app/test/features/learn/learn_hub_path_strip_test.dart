import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_path_strip.dart';

import '../../support/pump_app.dart';

void main() {
  testWidgets('a label over the stops in order; a tap anywhere opens the path', (tester) async {
    var taps = 0;
    await pumpLocalizedApp(
      tester,
      LearnHubPathStrip(
        label: 'Level 1 · stop 2 of 7',
        stops: [for (var i = 0; i < 5; i++) SizedBox(key: ValueKey('s$i'), width: 30, height: 30)],
        onTap: () => taps++,
      ),
      size: const Size(390, 400),
    );
    expect(find.text('Level 1 · stop 2 of 7'), findsOneWidget);
    final xs = [for (var i = 0; i < 5; i++) tester.getCenter(find.byKey(ValueKey('s$i'))).dx];
    expect(xs, orderedEquals([...xs]..sort()));
    await tester.tap(find.byKey(const ValueKey('s3')), warnIfMissed: false);
    await tester.tap(find.text('Level 1 · stop 2 of 7'));
    expect(taps, 2);
  });

  testWidgets('without onTap nothing reacts', (tester) async {
    await pumpLocalizedApp(tester, const LearnHubPathStrip(label: 'x', stops: [SizedBox(width: 10, height: 10)]));
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('a name under each stop, centred on it; the stop to do next in bold', (tester) async {
    await pumpLocalizedApp(
      tester,
      LearnHubPathStrip(
        label: 'x',
        stops: [for (var i = 0; i < 3; i++) SizedBox(key: ValueKey('s$i'), width: 30, height: 30)],
        labels: const ['One', 'Two', 'Three'],
        hereIndex: 1,
      ),
      size: const Size(390, 400),
    );
    for (final (i, name) in ['One', 'Two', 'Three'].indexed) {
      final stop = tester.getRect(find.byKey(ValueKey('s$i')));
      final text = tester.getRect(find.text(name));
      expect(text.center.dx, closeTo(stop.center.dx, 1));
      expect(text.top, greaterThan(stop.bottom));
    }
    expect(tester.widget<Text>(find.text('Two')).style?.fontWeight, FontWeight.w700);
    expect(tester.widget<Text>(find.text('One')).style?.fontWeight, isNot(FontWeight.w700));
  });
}
