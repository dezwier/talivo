import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_chapter.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_chapter_header.dart';
import 'package:archipelago/src/features/course/presentation/screens/theory_cards_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

User _user() => User(
      id: 7,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: 'it',
      createdAt: '2026-01-01T00:00:00Z',
    );

TheoryCard _card(int id, String key) => TheoryCard.fromJson(ruleFirstJson(id: id, title: 'Card $id', key: key));

void main() {
  late AuthProvider auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CardsView.instance.value = false;
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    mockAudioPlayerChannels();
  });
  tearDown(() => auth.dispose());

  Future<void> pumpScreen(WidgetTester tester, FakeCourseService service, {VoidCallback? onOpenLearn, bool settle = true}) async {
    await pumpLocalizedApp(
      tester,
      TheoryCardsScreen(service: service, onOpenLearn: onOpenLearn),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      size: const Size(390, 1400),
    );
    if (settle) await tester.pumpAndSettle();
  }

  // Three categories of three cards.
  final board = courseBoard([
    courseStep(1, category: 'introduction', inDeck: true, bin: 2, title: 'Hello'),
    courseStep(2, category: 'introduction', graduated: true, bin: 8, title: 'Alphabet'),
    courseStep(3, category: 'introduction', title: 'Not yet'),
    courseStep(4, category: 'phonology', inDeck: true, bin: 1, title: 'Vowels'),
    courseStep(5, category: 'phonology'),
    courseStep(6, category: 'phonology', hasCard: false),
    courseStep(7, category: 'morphology'),
    courseStep(8, category: 'morphology'),
    courseStep(9, category: 'morphology'),
  ]);

  testWidgets('lists the learned theory cards by stop in path order, with title and key, and Mastered on a graduated card (no bin)', (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': board},
      cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c'), 4: _card(4, 'a e i o u')},
    );
    await pumpScreen(tester, service);

    // Only the learner's chapter (The language: a card there is not learned yet) starts open.
    expect(find.text('Vowels'), findsNothing);
    await tester.tap(find.byKey(ValueKey<String>(TheoryCardsChapterHeader.headerKey(
        const TheoryDeckGroup(cefr: 'A1', category: 'phonology', cards: [])))));
    await tester.pumpAndSettle();

    final tiles = find.byType(TheoryDeckTile);
    expect(tiles, findsNWidgets(3));
    expect([for (final t in tester.widgetList<TheoryDeckTile>(tiles)) t.step.id], [1, 2, 4]);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('ciao'), findsOneWidget);
    expect(find.text('a e i o u'), findsOneWidget);
    expect(find.text('Not yet'), findsNothing);
    expect(find.textContaining('Bin '), findsNothing);
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.graduatedKey)), findsOneWidget);

    // Two groups, in path order: the introduction's stop, then the sounds'.
    final headers = find.byType(TheoryCardsChapterHeader);
    expect(headers, findsNWidgets(2));
    expect(tester.getTopLeft(find.text('Hello')).dy, lessThan(tester.getTopLeft(find.text('Vowels')).dy));
    expect(find.text('Sounds'), findsOneWidget);

    // The keys come from the cards, asked by id in batches of at most 30.
    expect(service.reviewCalls.single['card_ids'], [1, 2, 4]);
    // The count of learned cards in the title bar.
    expect(find.text('3 flashcards'), findsOneWidget);
  });

  testWidgets('a small card turns when dragged sideways to its rule; the test view hides its key', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c')});
    await pumpScreen(tester, service);
    final tile = find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(1)));
    Finder shown(Finder what) => find.descendant(of: tile, matching: what).hitTestable();
    expect(shown(find.text('ciao')), findsOneWidget, reason: 'the key on the art');
    expect(shown(find.textContaining('Use `lo`')), findsNothing);

    await tester.drag(tile, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(shown(find.textContaining('Use `lo`')), findsOneWidget, reason: 'the back explains: the rule');
    expect(find.byType(CardStackView), findsNothing, reason: 'a drag opens nothing');

    await tester.tap(find.byKey(const ValueKey<String>(CardsViewButton.buttonKey)));
    await tester.pumpAndSettle();
    expect(shown(find.text('Hello')), findsOneWidget, reason: 'its front again');
    expect(shown(find.text('ciao')), findsNothing, reason: 'the key is to be recalled');
  });

  testWidgets('tapping a card opens the full cards over the grid at it, the next one under it; the button closes them',
      (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': board},
      cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c'), 4: _card(4, 'a e i o u')},
    );
    await pumpScreen(tester, service);

    await tester.tap(find.text('Alphabet'));
    await tester.pumpAndSettle();
    expect(
      ModalRoute.of(tester.element(find.byType(CardStackView))),
      same(ModalRoute.of(tester.element(find.byType(TheoryCardsScreen)))),
      reason: 'in place, over the grid: no page pushed',
    );
    List<int> ids() => [for (final card in tester.widgetList<TheoryCardPreview>(find.byType(TheoryCardPreview))) card.step.id];
    expect(ids().take(2), [2, 4], reason: 'the tapped card, then the next (a folded chapter\'s too)');
    expect(service.cardCalls, isEmpty, reason: 'the grid already has the cards');
    expect(find.byKey(const ValueKey<String>(TheoryFlipCard.questionKey)), findsNothing, reason: 'immersion: the rule');

    // The card before is above: scrolled down to.
    await tester.drag(find.byType(TheoryCardPreview).first, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(ids().first, 1);

    // The test view, from the button over the full cards: each opens on its question.
    await tester.tap(find.byKey(const ValueKey<String>(CardsViewButton.buttonKey)).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(TheoryFlipCard.questionKey)), findsWidgets);

    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await tester.pumpAndSettle();
    expect(find.byType(CardStackView), findsNothing);
    expect(find.byType(TheoryCardPreview), findsNothing);
    // The cards' audio stop, from their last frame (it waits for the player, then a turn).
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('chapters (a topic at a level) fold: only the learner\'s starts open; a heading opens or folds it',
      (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        // A1 done.
        courseStep(1, category: 'introduction', inDeck: true, title: 'Hello'),
        courseStep(2, category: 'introduction', inDeck: true, title: 'Alphabet'),
        courseStep(3, category: 'introduction', graduated: true, title: 'Gender'),
        courseStep(4, category: 'phonology', inDeck: true, title: 'Vowels'),
        courseStep(5, category: 'phonology', inDeck: true, title: 'Stress'),
        courseStep(6, category: 'phonology', inDeck: true, title: 'Consonants'),
        // A2 sounds under way: the learner is here.
        courseStep(7, cefr: 'A2', category: 'phonology', inDeck: true, title: 'Long vowels'),
        courseStep(8, cefr: 'A2', category: 'phonology', title: 'Not yet'),
        courseStep(9, cefr: 'A2', category: 'phonology', title: 'Nor this'),
      ]),
    });
    await pumpScreen(tester, service);
    Finder heading(String cefr, String category) => find.byKey(ValueKey<String>(
        TheoryCardsChapterHeader.headerKey(TheoryDeckGroup(cefr: cefr, category: category, cards: const []))));

    expect(find.byType(TheoryCardsChapterHeader), findsNWidgets(3));
    expect(find.text('Long vowels'), findsOneWidget, reason: 'Sounds A2 open: the learner is there');
    expect(find.text('Hello'), findsNothing, reason: 'The language A1 folded');
    expect(find.text('Vowels'), findsNothing, reason: 'Sounds A1 folded: another level');
    expect(find.text('7 flashcards'), findsOneWidget, reason: 'the count is every learned card, folded or not');

    await tester.tap(heading('A1', 'introduction'));
    await tester.pump();
    await tester.pump(TheoryCardsChapter.duration ~/ 2);
    final fade = tester.widget<FadeTransition>(
        find.ancestor(of: find.text('Hello'), matching: find.byType(FadeTransition)).first);
    expect(fade.opacity.value, inExclusiveRange(0, 1), reason: 'halfway open, the cards still fading in');
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Long vowels'), findsOneWidget);

    await tester.tap(heading('A2', 'phonology'));
    await tester.pumpAndSettle();
    expect(find.text('Long vowels'), findsNothing);
    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('nothing learned yet: the empty note, and its button opens Learn', (tester) async {
    var opened = 0;
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([courseStep(1), courseStep(2), courseStep(3)]),
    });
    await pumpScreen(tester, service, onOpenLearn: () => opened++);

    expect(find.byKey(const ValueKey<String>(TheoryCardsScreen.emptyKey)), findsOneWidget);
    expect(find.text('Learn your first theory cards on Learn.'), findsOneWidget);
    expect(find.byType(TheoryDeckTile), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Learn'));
    expect(opened, 1);
  });

  testWidgets('while the board loads: placeholders at the size of the tiles', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao')});
    service.holdBoard('en', 'it');
    await pumpScreen(tester, service, settle: false);
    await tester.pump();

    final placeholders = find.byKey(const ValueKey<String>(TheoryCardsScreen.placeholderKey));
    expect(placeholders, findsWidgets);
    expect(tester.getSize(placeholders.first).height, TheoryDeckTile.height);

    service.releaseBoard('en', 'it', board);
    await tester.pumpAndSettle();
    expect(placeholders, findsNothing);
    expect(find.byType(TheoryDeckTile), findsNWidgets(2), reason: 'the open chapter\'s');
  });

  testWidgets('while the keys load the tile shows its title and a pulse where the key goes', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao')});
    service.heldReview = Completer<void>();
    await pumpScreen(tester, service, settle: false);
    await tester.pump();
    await tester.pump();

    expect(find.text('Hello'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.keyPlaceholderKey)), findsWidgets);

    service.heldReview!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.keyPlaceholderKey)), findsNothing);
    expect(find.text('ciao'), findsOneWidget);
  });

  testWidgets('a board that did not load says so, with a retry', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board})..boardError = Exception('offline');
    await pumpScreen(tester, service);
    expect(find.byKey(const ValueKey<String>(TheoryCardsScreen.failedKey)), findsOneWidget);

    service.boardError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryDeckTile), findsNWidgets(2), reason: 'the open chapter\'s');
  });

  testWidgets('under Apple\'s floating tab bar the list scrolls on until its end clears the bar', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board});
    Future<double> maxScroll(double bar) async {
      await pumpLocalizedApp(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(padding: EdgeInsets.only(bottom: bar)),
            child: TheoryCardsScreen(service: service),
          ),
        ),
        providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
        size: const Size(390, 200), // short: the folded chapters still run past it
      );
      await tester.pumpAndSettle();
      return tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;
    }

    final without = await maxScroll(0);
    expect(await maxScroll(90), without + 90);
  });
}

