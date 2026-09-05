import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';

void main() {
  testWidgets('left-edge swipe dismisses and keeps the underlay painted',
      (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(
                color: Colors.green,
                child: Center(child: Text('underlay')),
              ),
              OverlayDismissSwipe(
                onDismiss: () => dismissed = true,
                child: const ColoredBox(
                  color: Colors.white,
                  child: Center(child: Text('overlay')),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('underlay'), findsOneWidget);
    expect(find.text('overlay'), findsOneWidget);

    await tester.dragFrom(const Offset(8, 400), const Offset(120, 0));
    await tester.pump();

    expect(find.text('underlay'), findsOneWidget);
    expect(find.text('overlay'), findsOneWidget);
    expect(dismissed, isFalse);

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('short left-edge drag snaps back without dismissing',
      (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OverlayDismissSwipe(
            onDismiss: () => dismissed = true,
            child: const Center(child: Text('overlay')),
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(8, 400), const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(find.text('overlay'), findsOneWidget);
  });
}
