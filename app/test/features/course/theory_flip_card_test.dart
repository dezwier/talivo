import 'dart:math' as math;

import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_hero.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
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

const _fourRows = {
  'header': ['', 'būti'],
  'rows': [
    ['aš', 'esu'],
    ['tu', 'esi'],
    ['jis, ji', 'yra'],
    ['mes', 'esame'],
  ],
};

TheoryCard _card({
  String? imageUrl,
  Map<String, dynamic>? table = _table,
  int examples = 1,
  String? rule,
  String? key,
  String? category,
  String name = 'lo-before-z',
}) {
  final json = ruleFirstJson(
    imageUrl: imageUrl,
    key: key,
    category: category,
    name: name,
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

  Finder inHero(Finder finder) => find.descendant(of: find.byKey(_key(TheoryCardHero.heroKey)), matching: finder);

  group('the hero', () {
    testWidgets('without an image: the card\'s art, the topic label and the key on a surface label',
        (tester) async {
      await pump(tester, TheoryFlipCard(card: _card(key: 'il · lo', category: 'morphology')));
      expect(find.byKey(_key(TheoryCardFront.imageKey)), findsNothing);
      expect(inHero(find.byKey(_key(TheoryCardHero.artKey))), findsOneWidget);
      expect(inHero(find.text('Forms · A1')), findsOneWidget);
      expect(inHero(find.byKey(_key(TheoryCardHero.keyLabelKey))), findsOneWidget);
      expect(inHero(find.text('il · lo')), findsOneWidget);
      final keyText = tester.widget<Text>(find.byKey(_key(TheoryCardHero.keyTextKey)));
      expect(keyText.style!.fontSize, greaterThanOrEqualTo(28));
      expect(keyText.style!.color, TheoryCardTopic.morphology.ink(Brightness.light));
      // The title is in the body, under the hero.
      expect(inHero(find.text('lo before z')), findsNothing);
      expect(find.text('lo before z'), findsOneWidget);
      final art = tester.widget<TheoryCardArt>(find.byKey(_key(TheoryCardHero.artKey)));
      expect(art.seed, 11, reason: 'the card id picks the art');
    });

    testWidgets('with an image: the image fills the band, the key and the label on it, no art', (tester) async {
      // One frame only: the test HTTP client fails the image soon after.
      await pumpLocalizedApp(
        tester,
        Align(
          alignment: Alignment.topCenter,
          child: TheoryFlipCard(
            card: _card(key: 'il · lo', category: 'morphology', imageUrl: 'https://media.example/x.png'),
          ),
        ),
        size: const Size(390, 844),
      );
      expect(inHero(find.byKey(_key(TheoryCardFront.imageKey))), findsOneWidget);
      expect(inHero(find.byKey(_key(TheoryCardHero.artKey))), findsNothing);
      expect(inHero(find.text('Forms · A1')), findsOneWidget);
      expect(inHero(find.text('il · lo')), findsOneWidget);
      final withImage = tester.getSize(find.byKey(_key(TheoryCardHero.heroKey)));
      await pump(tester, TheoryFlipCard(card: _card(key: 'il · lo', category: 'morphology')));
      expect(tester.getSize(find.byKey(_key(TheoryCardHero.heroKey))), withImage, reason: 'art or image, one band');
    });

    testWidgets('an old card without a key shows its title in the hero, and the body starts with the rule',
        (tester) async {
      await pump(tester, TheoryFlipCard(card: _card(category: 'syntax')));
      expect(inHero(find.text('lo before z')), findsOneWidget);
      expect(find.text('lo before z'), findsOneWidget, reason: 'not again in the body');
      expect(inHero(find.text('Sentences · A1')), findsOneWidget);
    });

    testWidgets('dark mode: the key in the topic\'s light shade on the dark surface', (tester) async {
      await pumpLocalizedApp(
        tester,
        Align(alignment: Alignment.topCenter, child: TheoryFlipCard(card: _card(key: 'č = ch', category: 'phonology'))),
        size: const Size(390, 844),
        darkTheme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        themeMode: ThemeMode.dark,
      );
      await tester.pumpAndSettle();
      final keyText = tester.widget<Text>(find.byKey(_key(TheoryCardHero.keyTextKey)));
      expect(keyText.style!.color, TheoryCardTopic.phonology.ink(Brightness.dark));
      expect(TheoryCardTopic.phonology.ink(Brightness.dark).computeLuminance(), greaterThan(0.4));
    });
  });

  test('a topic per category; the name\'s first part when the category is missing; else Grammar', () {
    expect(
      {
        for (final c in [
          'morphology',
          'syntax',
          'phonology',
          'orthography',
          'lexicon_semantics',
          'discourse',
          'pragmatics',
          'introduction',
          'whatever',
          '',
        ])
          c: TheoryCardTopic.of(c),
      },
      {
        'morphology': TheoryCardTopic.morphology,
        'syntax': TheoryCardTopic.syntax,
        'phonology': TheoryCardTopic.phonology,
        'orthography': TheoryCardTopic.orthography,
        'lexicon_semantics': TheoryCardTopic.lexiconSemantics,
        'discourse': TheoryCardTopic.discourse,
        'pragmatics': TheoryCardTopic.pragmatics,
        'introduction': TheoryCardTopic.introduction,
        'whatever': TheoryCardTopic.grammar,
        '': TheoryCardTopic.grammar,
      },
    );
    expect(TheoryCardTopic.ofCard(_card(name: 'phonology.consonants.c_caron')), TheoryCardTopic.phonology);
    expect(TheoryCardTopic.ofCard(_card(category: 'syntax', name: 'phonology.x')), TheoryCardTopic.syntax);
  });

  testWidgets('every topic has its label and its own colour, readable on the card in light and dark',
      (tester) async {
    await pump(tester, const SizedBox());
    final l10n = AppLocalizations.of(tester.element(find.byType(SizedBox).first))!;
    expect(
      [for (final topic in TheoryCardTopic.values) topic.label(l10n)],
      ['Forms', 'Sentences', 'Sounds', 'Spelling', 'Words', 'Conversation', 'Usage', 'The language', 'Grammar'],
    );
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final (brightness, surface) in [
      (Brightness.light, AppColors.lightSurface),
      (Brightness.dark, AppColors.darkSurface),
    ]) {
      final inks = {for (final topic in TheoryCardTopic.values) topic.ink(brightness)};
      expect(inks, hasLength(TheoryCardTopic.values.length), reason: 'one colour per topic');
      for (final topic in TheoryCardTopic.values) {
        expect(contrast(topic.ink(brightness), surface), greaterThanOrEqualTo(4.5), reason: '$topic $brightness');
      }
    }
  });

  testWidgets('the front ends in a quiet hint to flip for the examples; not in a quiz', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card()));
    expect(find.byKey(_key(TheoryCardFront.flipHintKey)), findsOneWidget);
    expect(find.text('Flip for examples'), findsOneWidget);
    await pump(tester, TheoryFlipCard(card: _card(examples: 0)));
    expect(find.byKey(_key(TheoryCardFront.flipHintKey)), findsNothing);
    await pump(tester, TheoryFlipCard(card: _card(), quiz: true));
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.flipHintKey)), findsNothing);
  });

  testWidgets('a long rule and a 4-row table on a small phone: the front scrolls, nothing is cut', (tester) async {
    final rule = List.filled(4, 'Use `esu` for I am, `esi` for you are, and `yra` for the rest.').join(' ');
    await pump(
      tester,
      SizedBox(height: 420, child: TheoryFlipCard(card: _card(rule: rule, table: _fourRows, key: 'esu · esi · yra'))),
      size: const Size(320, 568),
    );
    expect(tester.takeException(), isNull);
    expect(cardSize(tester).height, 420);
    expect(find.text('esame'), findsOneWidget);
    final cardRect = tester.getRect(find.byKey(_key(TheoryFlipCard.cardKey)));
    expect(tester.getRect(find.text('esame')).top, greaterThan(cardRect.bottom), reason: 'below the fold at first');
    await tester.dragUntilVisible(find.text('esame'), find.byKey(_key(TheoryFlipCard.frontKey)), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('esame')).bottom, lessThanOrEqualTo(cardRect.bottom));
    expect(find.byKey(_key(TheoryCardFront.flipHintKey)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Finder inBackHero(Finder finder) =>
      find.descendant(of: find.byKey(_key(TheoryCardHero.backHeroKey)), matching: finder);

  testWidgets('the back: a short band with the art, "Examples" and the key, then the examples', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card(examples: 3, key: 'il · lo', category: 'morphology')));
    expect(find.byKey(_key(TheoryCardHero.backHeroKey)), findsNothing, reason: 'offstage on the front');
    await tapCard(tester);
    expect(inBackHero(find.byKey(_key(TheoryCardHero.artKey))), findsOneWidget);
    expect(inBackHero(find.text('Examples')), findsOneWidget);
    expect(inBackHero(find.text('il · lo')), findsOneWidget);
    expect(tester.getSize(find.byKey(_key(TheoryCardHero.backHeroKey))).height, lessThan(TheoryCardHero.height));
    expect(find.text('lo before z'), findsOneWidget, reason: 'the title, small, under the band');
    for (var i = 0; i < 3; i++) {
      expect(find.text('The backpack $i is heavy.'), findsOneWidget);
    }
  });

  testWidgets('the back of an old card without a key: the title in the band, once', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card(examples: 1)));
    await tapCard(tester);
    expect(inBackHero(find.text('Examples')), findsOneWidget);
    expect(inBackHero(find.text('lo before z')), findsOneWidget);
    expect(find.text('lo before z'), findsOneWidget);
  });

  testWidgets('a quiz back is the question, without the band', (tester) async {
    await pump(tester, TheoryFlipCard(card: _card(key: 'il · lo'), quiz: true));
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
    expect(find.byKey(_key(TheoryCardHero.backHeroKey)), findsNothing);
  });

  testWidgets('an image that does not load: the card\'s art instead, no grey box, labels on it', (tester) async {
    await pump(
      tester,
      TheoryFlipCard(card: _card(key: 'il · lo', category: 'morphology', imageUrl: 'https://media.example/x.png')),
    );
    // The test HTTP client answers 400: the image fails.
    for (var i = 0; i < 10 && inHero(find.byKey(_key(TheoryCardHero.artKey))).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(inHero(find.byKey(_key(TheoryCardHero.artKey))), findsOneWidget);
    final grey = Theme.of(tester.element(find.byType(TheoryFlipCard))).colorScheme.surfaceContainerHighest;
    expect(
      inHero(find.byWidgetPredicate((w) => w is ColoredBox && w.color == grey)),
      findsNothing,
    );
    expect(inHero(find.text('Forms · A1')), findsOneWidget);
    expect(inHero(find.byKey(_key(TheoryCardHero.keyLabelKey))), findsOneWidget);
    expect(inHero(find.text('il · lo')), findsOneWidget);
  });

  testWidgets('a key of 18 characters on an image fits a small phone', (tester) async {
    await pump(
      tester,
      TheoryFlipCard(card: _card(key: 'nežinau = ne+žinau', imageUrl: 'https://media.example/x.png')),
      size: const Size(320, 568),
    );
    expect(tester.takeException(), isNull);
    final hero = tester.getRect(find.byKey(_key(TheoryCardHero.heroKey)));
    final key = tester.getRect(find.byKey(_key(TheoryCardHero.keyTextKey)));
    expect(key.right, lessThanOrEqualTo(hero.right));
  });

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

  testWidgets('table cells show the forms without their backticks', (tester) async {
    await pump(
      tester,
      TheoryFlipCard(card: _card(table: const {
        'header': ['Word', 'Meaning'],
        'rows': [
          ['`čia`', 'here'],
          ['`ačiū`', 'thank you'],
        ],
      })),
    );
    expect(find.text('čia'), findsOneWidget);
    expect(find.text('`čia`'), findsNothing);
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

  testWidgets('a quiz starts on the question and does not turn, by tap or drag, until it is answered',
      (tester) async {
    final backVisible = <bool>[];
    await pump(
      tester,
      TheoryFlipCard(card: _card(), quiz: true, onBackVisibleChanged: backVisible.add),
    );
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);

    await tapCard(tester);
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget, reason: 'a tap does not turn it');
    await tester.drag(find.byKey(_key(TheoryFlipCard.cardKey)), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget, reason: 'nor a drag');
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
    expect(backVisible, isEmpty);

    await tester.tap(find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget, reason: 'answered: it turns as before');
    expect(backVisible, [false]);
    await tester.drag(find.byKey(_key(TheoryFlipCard.cardKey)), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(_key(TheoryQuestionView.promptKey)), findsOneWidget);
  });

  testWidgets('a wrong try does not let it turn; the question shown as answered does', (tester) async {
    final results = <TheoryResult>[];
    await pump(tester, TheoryFlipCard(card: _card(), quiz: true, onAnswered: results.add));
    await tester.tap(find.byKey(_key(TheoryQuestionView.choiceKey('a'))));
    await tester.pumpAndSettle();
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
    await tester.tap(find.byKey(_key(TheoryQuestionView.choiceKey('b'))));
    await tester.pumpAndSettle();
    expect(results, [TheoryResult.fail]);
    expect(played, [false, true]);

    await pump(tester, TheoryFlipCard(key: const ValueKey('answered'), card: _card(), quiz: true, answered: true));
    await tapCard(tester);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget);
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
