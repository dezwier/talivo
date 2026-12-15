import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/tutorial_step_card.dart';
import '../support/pump_app.dart';

void main() {
  Future<OverlayEntry> showStep(
    WidgetTester tester, {
    required GlobalKey targetKey,
    required Alignment targetAlignment,
    required int step,
    required List<String> messages,
    void Function(int)? onStepChanged,
  }) async {
    setTestViewSize(tester, const Size(390, 844));
    late BuildContext hostContext;
    await pumpLocalizedApp(
      tester,
      Builder(
        builder: (context) {
          hostContext = context;
          return Align(
            alignment: targetAlignment,
            child: SizedBox(key: targetKey, width: 90, height: 56),
          );
        },
      ),
      locale: const Locale('en'),
    );
    final entry = createTutorialOverlayEntry(
      context: hostContext,
      step: step,
      config: TutorialStepConfig(
        messages: messages,
        keys: [for (final _ in messages) targetKey],
        hasIntro: false,
      ),
      onRemove: () {},
      onStepChanged: onStepChanged ?? (_) {},
    );
    Overlay.of(hostContext).insert(entry);
    await tester.pumpAndSettle();
    addTearDown(entry.remove);
    return entry;
  }

  testWidgets('a step splits its title, points down at a tab, and goes on',
      (tester) async {
    final target = GlobalKey();
    final steps = <int>[];
    await showStep(
      tester,
      targetKey: target,
      targetAlignment: Alignment.bottomLeft,
      step: 0,
      messages: const ['Welcome!\n\nCards holds every word.', 'Second'],
      onStepChanged: steps.add,
    );

    final card = tester.widget<TutorialStepCard>(find.byType(TutorialStepCard));
    expect(card.title, 'Welcome!');
    expect(card.body, 'Cards holds every word.');
    expect(card.pointer, TutorialCardPointer.down);
    expect(find.text('Previous'), findsNothing);

    final cardRect = tester.getRect(find.byType(TutorialStepCard));
    final targetRect = tester.getRect(find.byKey(target));
    expect(cardRect.bottom, lessThanOrEqualTo(targetRect.top));
    expect(cardRect.left, greaterThanOrEqualTo(16));
    expect(cardRect.right, lessThanOrEqualTo(390 - 16));

    await tester.tap(find.text('Next'));
    expect(steps, [1]);
  });

  testWidgets('a target at the top gets the card below it, ending in Done',
      (tester) async {
    final target = GlobalKey();
    await showStep(
      tester,
      targetKey: target,
      targetAlignment: Alignment.topLeft,
      step: 1,
      messages: const ['First', 'Tap the flag.'],
    );

    final card = tester.widget<TutorialStepCard>(find.byType(TutorialStepCard));
    expect(card.title, isNull);
    expect(card.pointer, TutorialCardPointer.up);
    expect(find.text('Previous'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(
      tester.getRect(find.byType(TutorialStepCard)).top,
      greaterThanOrEqualTo(tester.getRect(find.byKey(target)).bottom),
    );
  });
}
