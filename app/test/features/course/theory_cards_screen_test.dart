import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_overlay.dart';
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

  testWidgets('tapping a card opens it over the dimmed grid; a tap on the dim closes it', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao')});
    await pumpScreen(tester, service);

    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryCardPreview), findsOneWidget);
    expect(find.text('Card 1'), findsWidgets, reason: 'the card itself');
    expect(
      ModalRoute.of(tester.element(find.byType(TheoryCardOverlay))),
      same(ModalRoute.of(tester.element(find.byType(TheoryCardsScreen)))),
      reason: 'in place, over the grid: no page pushed',
    );
    expect(find.byType(TheoryDeckTile), findsNWidgets(2), reason: 'the grid stays, under the dim (the open chapter)');
    final card = tester.getRect(find.byType(TheoryCardPreview));
    final screen = tester.getRect(find.byType(TheoryCardsScreen));
    expect(card.center.dy, moreOrLessEquals(screen.center.dy, epsilon: 1), reason: 'in the middle');

    // The dim above the card.
    await tester.tapAt(Offset(screen.center.dx, (screen.top + card.top) / 2));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryCardPreview), findsNothing);
    expect(find.byType(TheoryCardOverlay), findsNothing);
    // The card's audio stop, from its last frame (it waits for the player, then a turn).
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('the opened card slides up or down to close; a short slide springs back', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao')});
    await pumpScreen(tester, service);
    final card = find.byType(TheoryCardPreview);

    Future<void> settle() async {
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
    }

    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    final rest = tester.getRect(card);
    await tester.timedDrag(card, const Offset(0, 60), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(card, findsOneWidget, reason: 'not far enough');
    expect(tester.getRect(card).top, moreOrLessEquals(rest.top, epsilon: 0.5), reason: 'back in the middle');

    await tester.timedDrag(card, const Offset(0, 200), const Duration(milliseconds: 600));
    await settle();
    expect(card, findsNothing, reason: 'slid down');

    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    await tester.fling(card, const Offset(0, -80), 1500);
    await settle();
    expect(card, findsNothing, reason: 'flung up');
  });

  testWidgets('a side long enough to scroll scrolls first; pulled past its top, the card slides away', (tester) async {
    final long = TheoryCard.fromJson(ruleFirstJson(id: 1, title: 'Card 1', key: 'ciao', examples: [
      for (var i = 0; i < 30; i++) {'text': 'Esempio $i.', 'translation': 'Example $i.'},
    ]));
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: long});
    await pumpScreen(tester, service);
    final card = find.byType(TheoryCardPreview);
    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    await tester.tap(card); // the examples
    await tester.pumpAndSettle();

    await tester.timedDrag(card, const Offset(0, -200), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(card, findsOneWidget, reason: 'the examples scrolled instead');
    await tester.timedDrag(card, const Offset(0, 500), const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(card, findsNothing, reason: 'back at the top, then pulled down');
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

