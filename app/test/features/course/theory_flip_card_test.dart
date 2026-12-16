import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import '../../support/pump_app.dart';
import 'theory_card_fixtures.dart';

ValueKey<String> _key(String name) => ValueKey<String>(name);

const _table = {
  'header': ['Article', 'Before'],
  'rows': [
    ['il', 'consonant'],
    ['lo', 'z'],
  ],
};

TheoryCard _card({String? imageUrl, Map<String, dynamic>? table = _table, int examples = 1, String? rule}) {
  final json = ruleFirstJson(
    imageUrl: imageUrl,
    table: table,
    examples: [
      for (var i = 0; i < examples; i++) {'text': 'Lo zaino $i è pesante.', 'translation': 'The backpack $i is heavy.'},
    ],
  );
  if (rule != null) (json['content'] as Map<String, dynamic>)['rule'] = rule;
  return TheoryCard.fromJson(json);
}

void main() {
  late List<bool> played;

  setUp(() {
    played = [];
    AnswerSounds.debugOnPlay = played.add;
  });
  tearDown(() => AnswerSounds.debugOnPlay = null);

  Future<void> pump(WidgetTester tester, Widget card, {Size size = const Size(390, 844)}) async {
    await pumpLocalizedApp(
      tester,
      Align(alignment: Alignment.topCenter, child: card),
      size: size,
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapCard(WidgetTester tester) async {
    // The card's top-right corner: away from anything on its sides that takes taps.
    final rect = tester.getRect(find.byKey(_key(TheoryFlipCard.cardKey)));
    await tester.tapAt(rect.topRight + const Offset(-12, 8));
    await tester.pumpAndSettle();
  }

  Size cardSize(WidgetTester tester) => tester.getSize(find.byKey(_key(TheoryFlipCard.cardKey)));

  testWidgets('the front: image band, title, rule and table, as wide as a word card', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card(imageUrl: 'https://media.example/x.png')));
    expect(find.byKey(_key(TheoryCardFront.imageKey)), findsOneWidget);
    expect(find.text('lo before z'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsNothing);
    expect(cardSize(tester).width, dictionaryCardContentWidth(390));
  });

  testWidgets('without an image the front is complete and the card keeps a card shape', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card(table: null)));
    expect(find.byKey(_key(TheoryCardFront.imageKey)), findsNothing);
    expect(find.text('lo before z'), findsOneWidget);
    final size = cardSize(tester);
    expect(size.height, greaterThanOrEqualTo(size.width));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap turns it to the examples and back', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card()));
    final before = cardSize(tester);
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsOneWidget);
    expect(find.text('The backpack 0 is heavy.'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
    expect(cardSize(tester), before, reason: 'both sides share one size');
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget);
  });

  testWidgets('a sideways drag turns it too', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card()));
    await tester.drag(find.byKey(_key(TheoryFlipCard.cardKey)), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsOneWidget);
  });

  testWidgets('a quiz starts on the question; turning to the rule is reported', (tester) async {
    final backVisible = <bool>[];
    await pump(
      tester,
      TheoryFlipCard(card: _card(), quiz: true, onBackVisibleChanged: backVisible.add),
    );
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
    expect(backVisible, isEmpty);

    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget);
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsNothing);
    expect(backVisible, [false]);
  });

  testWidgets('a half-answered question keeps its wrong try while the card is turned', (tester) async {
    final results = <TheoryResult>[];
    await pump(tester, TheoryFlipCard(card: _card(), quiz: true, onAnswered: results.add));
    await tester.tap(find.byKey(_key(TheoryQuestionView.choiceKey('a'))));
    await tester.pumpAndSettle();
    await tapCard(tester);
    await tapCard(tester);
    await tester.tap(find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    expect(results, [TheoryResult.fail]);
    expect(played, [false, true]);
  });

  testWidgets('long content scrolls inside the card, which stays within its room', (tester) async {
    final long = List.filled(30, 'A long rule sentence that keeps going.').join(' ');
    await pump(
      tester,
      SizedBox(height: 500, child: TheoryFlipCard(card: _card(rule: long, examples: 12))),
    );
    expect(tester.takeException(), isNull);
    expect(cardSize(tester).height, 500);
    await tester.drag(find.text('lo before z'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapCard(tester);
    expect(find.text('The backpack 0 is heavy.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one height from the room it gets: every side, every card, image or not, answered or not',
      (tester) async {
    Future<Size> sizeOf(Widget card) async {
      await pump(tester, SizedBox(height: 600, child: card));
      return cardSize(tester);
    }

    final sizes = <String, Size>{
      'with image': await sizeOf(TheoryFlipCard(card: _card(imageUrl: 'https://media.example/x.png'))),
      'without image': await sizeOf(TheoryFlipCard(card: _card(table: null, examples: 0))),
      'long': await sizeOf(TheoryFlipCard(card: _card(examples: 12, rule: List.filled(40, 'Long.').join(' ')))),
      'quiz': await sizeOf(TheoryFlipCard(card: _card(), quiz: true)),
      'quiz answered': await sizeOf(TheoryFlipCard(card: _card(), quiz: true, answered: true)),
    };
    await tapCard(tester);
    sizes['quiz answered, turned'] = cardSize(tester);
    expect(sizes.values.toSet(), {Size(dictionaryCardContentWidth(390), 600)}, reason: '$sizes');
  });

  testWidgets('without a bounded room the card keeps a fixed card shape', (tester) async {
    await pumpLocalizedApp(
      tester,
      SingleChildScrollView(child: TheoryFlipCard(card: _card())),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    final width = dictionaryCardContentWidth(390);
    expect(cardSize(tester), Size(width, width * TheoryFlipCard.unboundedAspect));
  });
}
