import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_ui/lfd_ui.dart';

import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';

import '../support/pump_app.dart';

/// A home that redraws when the edge lock changes, a grid of small cards with floating buttons,
/// and the full cards over it: as the Cards tab stands in the app.
class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  final lock = ScaffoldDrawerDragLockController();
  int? open;

  @override
  void initState() {
    super.initState();
    lock.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    lock.dispose();
    super.dispose();
  }

  Widget _card(String text) => TurnableCard(
        fixedFaceHeight: 300,
        front: Center(child: Text('front $text')),
        back: Center(child: Text('back $text')),
      );

  @override
  Widget build(BuildContext context) {
    return ScaffoldDrawerDragLockScope(
      controller: lock,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            ListView(
              children: [
                CardTileRow(
                  columns: 3,
                  height: 120,
                  children: [
                    for (var i = 0; i < 3; i++)
                      CardTile(
                        key: ValueKey<String>('tile-$i'),
                        front: Text('tile $i'),
                        back: Text('tile back $i'),
                        onTap: () => setState(() => open = i),
                      ),
                  ],
                ),
              ],
            ),
            CardsFloatingButtons(covered: open != null, children: const [CardsViewButton()]),
            if (open != null)
              CardStackView(
                itemCount: 3,
                initialIndex: open!,
                onClose: () => setState(() => open = null),
                itemBuilder: (context, i) => CardStackItem(child: _card('$i')),
              ),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets('a full card fills its place down to the gutter, whatever the bottom safe area', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(bottom: 90)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topCenter,
            child: CardStackItem(
              key: ValueKey<String>('item'),
              child: SafeArea(top: false, child: SizedBox.expand(key: ValueKey<String>('card'))),
            ),
          ),
        ),
      ),
    );
    final item = tester.getRect(find.byKey(const ValueKey<String>('item')));
    final card = tester.getRect(find.byKey(const ValueKey<String>('card')));
    expect(item.bottom - card.bottom, 16);
  });

  testWidgets('a card turning as the full cards open or close breaks nothing', (tester) async {
    await pumpLocalizedApp(tester, const _Home(), scaffold: false, size: const Size(390, 844));
    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
    }

    // A small card turned, and opened while it still turns.
    await tester.drag(find.byKey(const ValueKey<String>('tile-1')), const Offset(-60, 0));
    await frames(3);
    await tester.tap(find.byKey(const ValueKey<String>('tile-0')));
    await frames(8);
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // A full card turned, and the full cards closed while it still turns.
    await tester.tap(find.text('front 0'));
    await frames(4);
    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await frames(8);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsNothing);
  });

  testWidgets('a full card turning shows the full cards\' buttons only, not the grid\'s', (tester) async {
    await pumpLocalizedApp(tester, const _Home(), scaffold: false, size: const Size(390, 844));
    final viewButton = find.byKey(const ValueKey<String>(CardsViewButton.buttonKey));
    await tester.tap(find.byKey(const ValueKey<String>('tile-0')));
    await tester.pumpAndSettle();
    expect(viewButton, findsOneWidget);

    await tester.tap(find.text('front 0'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(viewButton, findsOneWidget, reason: 'frame $i of the turn');
    }
    await tester.pumpAndSettle();
    expect(viewButton, findsOneWidget);
  });
}
