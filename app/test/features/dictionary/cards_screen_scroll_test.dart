import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import '../../support/cards_screen_harness.dart';

void main() {
  testWidgets('scrollToTop returns the Learn sub-tab hub list to the start',
      (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    final listFinder = find.byKey(const ValueKey<String>('learn-hub-list'));
    expect(listFinder, findsOneWidget);
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -300));
    await pumpHubFrames(tester);
    expect(controller.offset, greaterThan(0));

    harness.key.currentState!.scrollToTop();
    await pumpHubFrames(tester);
    expect(controller.offset, 0);
  });

  testWidgets('Show cards opens My cards and dismiss closes it',
      (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-my-cards-dismiss')));
    await tester.pump();
    await pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );
  });

  testWidgets('left-edge swipe dismisses My cards', (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsOneWidget,
    );

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await pumpHubFrames(tester);

    expect(
      find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('learn-hub-list')),
      findsOneWidget,
    );
  });

  testWidgets('My cards title bar is in the card list, not a pinned bar',
      (tester) async {
    final harness = CardsScreenHarness();
    addTearDown(harness.dispose);
    await harness.pump(tester);

    await tester
        .tap(find.byKey(const ValueKey<String>('cards-hub-show-cards')));
    await tester.pump();
    await pumpHubFrames(tester);

    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(CardsMyCardsTitleBar),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byKey(const ValueKey<String>('cards-my-cards-dismiss')),
      ),
      findsOneWidget,
    );
  });
}
