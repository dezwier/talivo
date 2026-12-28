import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

import '../../support/pump_app.dart';

PairedDictionaryItem _item(int id, String native, String learning, {CardKind kind = CardKind.words}) =>
    PairedDictionaryItem(
      conceptId: id,
      kind: kind,
      cards: [
        DictionaryCard(id: id * 10, conceptId: id, languageCode: 'en', translation: native),
        DictionaryCard(id: id * 10 + 1, conceptId: id, languageCode: 'nl', translation: learning),
      ],
    );

void main() {
  final items = [
    _item(1, 'house', 'huis'),
    _item(2, 'tree', 'boom'),
    _item(3, 'dog', 'hond'),
    _item(4, 'cat', 'kat'),
  ];

  Future<List<int>> pump(WidgetTester tester, {bool test = false}) async {
    final opened = <int>[];
    await pumpLocalizedApp(
      tester,
      CustomScrollView(
        slivers: [
          WordCardGridSliver(
            itemCount: items.length,
            tileBuilder: (context, index) => WordCardTile(
              item: items[index],
              nativeLanguage: 'en',
              learningLanguage: 'nl',
              test: test,
              onTap: () => opened.add(items[index].conceptId),
            ),
          ),
        ],
      ),
      size: const Size(390, 844),
      providers: dictionaryItemProviders(),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return opened;
  }

  Finder tile(int id) => find.byKey(ValueKey<String>(WordCardTile.tileKey(id)));
  Finder shown(int id, String word) => find.descendant(of: tile(id), matching: find.text(word)).hitTestable();

  testWidgets('three small cards a row: a picture and the word, the learning language first', (tester) async {
    await pump(tester);
    final first = tester.getRect(tile(1));
    expect(first.left, 16);
    expect(first.width, closeTo((390 - 32 - 2 * CardTileRow.defaultSpacing) / 3, 0.01));
    expect(tester.getRect(tile(3)).right, closeTo(390 - 16, 0.01));
    expect(tester.getRect(tile(3)).top, first.top);
    expect(tester.getRect(tile(4)).top, greaterThan(first.bottom), reason: 'the fourth starts the next row');
    expect(shown(1, 'huis'), findsOneWidget);
    expect(shown(1, 'house'), findsNothing);
  });

  testWidgets('phrases: two cards a row, and a sentence takes at most three lines', (tester) async {
    const long = 'Ik zou graag een kopje koffie willen bestellen en daarna nog een stuk taart als dat kan alstublieft';
    final phrases = [
      _item(1, 'I would like a coffee', long, kind: CardKind.sentences),
      _item(2, 'Good morning', 'Goedemorgen', kind: CardKind.sentences),
      _item(3, 'See you', 'Tot ziens', kind: CardKind.sentences),
    ];
    await pumpLocalizedApp(
      tester,
      CustomScrollView(
        slivers: [
          WordCardGridSliver(
            kind: CardKind.sentences,
            itemCount: phrases.length,
            tileBuilder: (context, index) =>
                WordCardTile(item: phrases[index], nativeLanguage: 'en', learningLanguage: 'nl', onTap: () {}),
          ),
        ],
      ),
      size: const Size(390, 844),
      providers: dictionaryItemProviders(),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final first = tester.getRect(tile(1));
    expect(first.width, closeTo((390 - 32 - CardTileRow.defaultSpacing) / 2, 0.01));
    expect(tester.getRect(tile(2)).right, closeTo(390 - 16, 0.01));
    expect(tester.getRect(tile(2)).top, first.top);
    expect(tester.getRect(tile(3)).top, greaterThan(first.bottom), reason: 'the third starts the next row');

    final sentence = tester.widget<Text>(find.descendant(of: tile(1), matching: find.text(long)).first);
    expect(sentence.maxLines, 3);
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: tile(1), matching: find.text(long)).first);
    expect(paragraph.didExceedMaxLines, isTrue, reason: 'a longer sentence is cut after the third line');
    expect(paragraph.size.height, lessThan(first.height), reason: 'three lines fit on the picture');
  });

  testWidgets('a word still takes at most two lines, also when shown among phrases', (tester) async {
    await pump(tester);
    expect(tester.widget<Text>(find.descendant(of: tile(1), matching: find.text('huis')).first).maxLines, 2);
  });

  test('columns: three or more for words, two or more for phrases', () {
    expect(WordCardTile.columnsFor(358, CardKind.words), 3);
    expect(WordCardTile.columnsFor(358, CardKind.sentences), 2);
    expect(WordCardTile.columnsFor(1000, CardKind.words), CardTileRow.columnsFor(1000));
    expect(WordCardTile.columnsFor(1000, CardKind.sentences), 3);
  });

  testWidgets('a sideways drag turns it to the native word; a tap opens it', (tester) async {
    final opened = await pump(tester);
    await tester.drag(tile(1), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(shown(1, 'house'), findsOneWidget);
    expect(opened, isEmpty);

    await tester.tap(tile(2));
    await tester.pumpAndSettle();
    expect(opened, [2]);
    expect(shown(2, 'boom'), findsOneWidget, reason: 'a tap does not turn it');
  });

  testWidgets('the test view has the native word on the front', (tester) async {
    await pump(tester, test: true);
    expect(shown(1, 'house'), findsOneWidget);
    expect(shown(1, 'huis'), findsNothing);
  });

  testWidgets('a card mid-turn stays in its place; the screen around it redrawn then breaks nothing', (tester) async {
    late StateSetter redraw;
    Widget grid() => CustomScrollView(
          slivers: [
            WordCardGridSliver(
              itemCount: items.length,
              tileBuilder: (context, index) => WordCardTile(
                item: items[index],
                nativeLanguage: 'en',
                learningLanguage: 'nl',
                onTap: () {},
              ),
            ),
          ],
        );
    await pumpLocalizedApp(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          redraw = setState;
          return Scaffold(body: grid());
        },
      ),
      scaffold: false,
      size: const Size(390, 844),
      providers: dictionaryItemProviders(),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final gesture = await tester.startGesture(tester.getCenter(tile(1)));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    bool inViewport() {
      RenderObject? node = tester.renderObject(find.descendant(of: tile(1), matching: find.text('huis')));
      while (node != null) {
        if (node is RenderViewport) return true;
        node = node.parent;
      }
      return false;
    }

    expect(inViewport(), isTrue, reason: 'not lifted onto the overlay: the full cards may open over it');
    redraw(() {});
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
