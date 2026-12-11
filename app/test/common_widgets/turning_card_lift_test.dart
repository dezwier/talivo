import 'package:archipelago/src/common_widgets/turning_card_lift.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int value = 0;

  @override
  Widget build(BuildContext context) => Text('card $value');
}

void main() {
  final counterKey = GlobalKey<_CounterState>();
  var fabTaps = 0;

  Widget app({required bool lifted}) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('bar')),
        body: Stack(
          children: [
            ListView(
              children: [
                for (var i = 0; i < 4; i++)
                  SizedBox(
                    height: 200,
                    child: i == 1
                        ? TurningCardLift(
                            lifted: lifted,
                            child: Container(
                              key: const ValueKey('card'),
                              height: 180,
                              color: Colors.blue,
                              child: _Counter(key: counterKey),
                            ),
                          )
                        : Container(color: Colors.red),
                  ),
              ],
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: AboveTurningCards(
                child: FloatingActionButton(
                  key: const ValueKey('fab'),
                  onPressed: () => fabTaps++,
                  child: const Icon(Icons.add),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Outside the Scaffold's layout means painted on the overlay, above the page.
  bool onOverlay(WidgetTester tester, Finder finder) {
    RenderObject? node = tester.renderObject(finder);
    while (node != null) {
      if (node is RenderCustomMultiChildLayoutBox) return false;
      node = node.parent;
    }
    return true;
  }

  testWidgets('a lifted card moves on top, in place, and keeps its state',
      (tester) async {
    await tester.pumpWidget(app(lifted: false));
    final card = find.byKey(const ValueKey('card'));
    final fab = find.byKey(const ValueKey('fab'));
    final restRect = tester.getRect(card);
    final fabRect = tester.getRect(fab);
    expect(onOverlay(tester, card), isFalse);
    counterKey.currentState!.value = 7;

    await tester.pumpWidget(app(lifted: true));
    await tester.pump();
    expect(onOverlay(tester, card), isTrue);
    expect(onOverlay(tester, fab), isTrue);
    expect(tester.getRect(card), restRect);
    expect(tester.getRect(fab), fabRect);
    expect(counterKey.currentState!.value, 7);

    // The floating button stays on top and takes taps.
    await tester.tap(fab);
    expect(fabTaps, 1);

    await tester.pumpWidget(app(lifted: false));
    await tester.pump();
    expect(onOverlay(tester, card), isFalse);
    expect(onOverlay(tester, fab), isFalse);
    expect(tester.getRect(card), restRect);
    expect(counterKey.currentState!.value, 7);
  });
}
