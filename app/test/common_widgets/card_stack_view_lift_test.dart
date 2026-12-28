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
  final anchors = CardGridAnchors<int>();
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
                      anchors.anchor(
                        i,
                        CardTile(
                          key: ValueKey<String>('tile-$i'),
                          front: Text('tile $i'),
                          back: Text('tile back $i'),
                          onTap: () => setState(() => open = i),
                        ),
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
                tiles: anchors.tiles(
                  const [0, 1, 2],
                  build: (context, i) =>
                      CardTile(front: Text('tile $i'), back: Text('tile back $i'), onTap: null),
                ),
                itemBuilder: (context, i) => CardStackItem(key: ValueKey<String>('full-$i'), child: _card('$i')),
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

  testWidgets('a swipe from the left edge closes as the close button does: the card shrinks back into its small card',
      (tester) async {
    await pumpLocalizedApp(tester, const _Home(), scaffold: false, size: const Size(390, 844));
    final tile = tester.getRect(find.byKey(const ValueKey<String>('tile-1')));
    await tester.tap(find.byKey(const ValueKey<String>('tile-1')));
    await tester.pumpAndSettle();
    final view = find.byKey(const ValueKey<String>(CardStackView.viewKey));
    final open = tester.getRect(find.text('front 1'));

    final gesture = await tester.startGesture(const Offset(6, 400));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getRect(view).left, 0, reason: 'the cards do not slide off sideways');
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 150));
    expect(view, findsOneWidget, reason: 'still closing');
    expect(tester.getRect(view).left, 0);
    final face = find.byKey(const ValueKey<String>(CardStackView.morphTileKey));
    expect(face, findsOneWidget, reason: 'the small card\'s face travels back, as on the close button');
    final midway = tester.getRect(find.text('front 1'));
    expect(midway.width, lessThan(open.width), reason: 'shrinking towards its small card');
    await tester.pumpAndSettle();
    expect(view, findsNothing);
    expect(tester.getRect(find.byKey(const ValueKey<String>('tile-1'))), tile);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short drag from the left edge closes nothing', (tester) async {
    await pumpLocalizedApp(tester, const _Home(), scaffold: false, size: const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey<String>('tile-1')));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(6, 400));
    await gesture.moveBy(const Offset(10, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsOneWidget);
  });

  testWidgets('the tapped card grows out of its small card, and closing shrinks it back into it', (tester) async {
    await pumpLocalizedApp(tester, const _Home(), scaffold: false, size: const Size(390, 844));
    final tile = tester.getRect(find.byKey(const ValueKey<String>('tile-1')));
    // Where the card is drawn: its first face, through the morph's transform.
    Rect shown() => tester.getRect(find.text('front 1'));
    double opacityOf(String text) => tester
        .widgetList<Opacity>(find.ancestor(of: find.text(text), matching: find.byType(Opacity)))
        .map((o) => o.opacity)
        .fold(1.0, (a, b) => a * b);

    await tester.tap(find.byKey(const ValueKey<String>('tile-1')));
    await tester.pump(); // built, unseen
    await tester.pump(); // measured: the morph starts at the small card
    await tester.pump(const Duration(milliseconds: 20));
    // The small card's own face travels on the shape; the grid's one is not drawn meanwhile.
    final face = find.byKey(const ValueKey<String>(CardStackView.morphTileKey));
    expect(face, findsOneWidget);
    expect(find.descendant(of: face, matching: find.text('tile 1')), findsOneWidget);
    bool inGrid() => tester
        .widget<Visibility>(
            find.ancestor(of: find.byKey(const ValueKey<String>('tile-1')), matching: find.byType(Visibility)).first)
        .visible;
    expect(inGrid(), isFalse, reason: 'the grid\'s own is not drawn');
    expect(tile.inflate(12).contains(tester.getRect(face).center), isTrue);
    final early = shown();
    expect(tile.inflate(40).contains(early.center), isTrue, reason: 'still about where its small card is');
    await tester.pump(const Duration(milliseconds: 150));
    final midway = shown();
    expect(midway.width, greaterThan(early.width), reason: 'growing');
    expect(opacityOf('front 2'), inExclusiveRange(0, 1), reason: 'the next card fades in');
    await tester.pumpAndSettle();
    final full = shown();
    expect(face, findsNothing, reason: 'the full card stands alone');
    expect(full.width, greaterThan(midway.width));
    expect(opacityOf('front 2'), 1);
    expect(tester.takeException(), isNull);

    // Closing: back to its small card, then gone.
    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    // Its small card is brought on screen over two frames, then the way back starts.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 190));
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsOneWidget, reason: 'still closing');
    final late = shown();
    expect(late.width, lessThan(full.width));
    expect(tile.inflate(60).contains(late.center), isTrue, reason: 'nearly back in its small card');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsNothing);
    expect(inGrid(), isTrue, reason: 'its small card is back in the grid');
    expect(tester.takeException(), isNull);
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
