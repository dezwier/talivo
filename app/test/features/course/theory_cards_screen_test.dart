import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/features/course/presentation/controllers/rules_filter.dart';
import 'package:archipelago/src/features/course/presentation/controllers/theory_cards_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/filter/rules_filter_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/screens/theory_cards_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';

import '../../support/fake_connectivity.dart';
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
  late FakeConnectivity connectivity;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CardsView.instance.value = false;
    connectivity = FakeConnectivity();
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    mockAudioPlayerChannels();
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
  });

  Future<void> pumpScreen(WidgetTester tester, FakeCourseService service, {VoidCallback? onOpenLearn, bool settle = true}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    await pumpLocalizedApp(
      tester,
      TheoryCardsScreen(service: service, onOpenLearn: onOpenLearn),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(390, 1400),
    );
    if (settle) await tester.pumpAndSettle();
  }

  // Three categories of three cards. The new cards take Premium, so none is open to learn now.
  final board = courseBoard([
    courseStep(1, category: 'introduction', inDeck: true, bin: 2, title: 'Hello'),
    courseStep(2, category: 'introduction', graduated: true, bin: 8, title: 'Alphabet'),
    courseStep(3, category: 'introduction', locked: true, title: 'Not yet'),
    courseStep(4, category: 'phonology', inDeck: true, bin: 1, title: 'Vowels'),
    courseStep(5, category: 'phonology'),
    courseStep(6, category: 'phonology', hasCard: false),
    courseStep(7, category: 'morphology'),
    courseStep(8, category: 'morphology'),
    courseStep(9, category: 'morphology'),
  ]);

  testWidgets('lists every learned theory card in one grid in path order, each with its title and topic, and Mastered on a graduated card (no bin)', (tester) async {
    final service = FakeCourseService(
      boards: {'en-it': board},
      cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c'), 4: _card(4, 'a e i o u')},
    );
    await pumpScreen(tester, service);

    final tiles = find.byType(TheoryDeckTile);
    expect(tiles, findsNWidgets(3), reason: 'every learned card, no chapter folded');
    expect([for (final t in tester.widgetList<TheoryDeckTile>(tiles)) t.step.id], [1, 2, 4]);
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Vowels'), findsOneWidget);
    expect(find.text('Not yet'), findsNothing);
    expect(find.textContaining('Bin '), findsNothing);
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.graduatedKey)), findsOneWidget);

    // One row, in path order: the introduction's cards, then the sounds'.
    expect(tester.getTopLeft(find.text('Hello')).dx, lessThan(tester.getTopLeft(find.text('Vowels')).dx));
    expect(tester.getTopLeft(find.text('Hello')).dy, tester.getTopLeft(find.text('Vowels')).dy);
    expect(tester.getSize(tiles.first).height, TheoryDeckTile.height);

    // The topic on each side of each tile, in place of the key; no chapter heading.
    Finder front(int id, Finder what) =>
        find.descendant(of: find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(id))), matching: what).hitTestable();
    expect(front(1, find.text('The language')), findsOneWidget);
    expect(front(4, find.text('Sounds')), findsOneWidget);
    expect(front(1, find.text('ciao')), findsNothing, reason: 'the key is on the back');
    expect(find.text('A1'), findsNothing);

    // The keys come from the cards, asked by id in batches of at most 30.
    expect(service.reviewCalls.single['card_ids'], [1, 2, 4]);
    // The count of learned cards in the title bar.
    expect(find.text('3 flashcards'), findsOneWidget);
  });

  testWidgets('the filter button opens the filters: a search on the title, the subjects and the types narrow the grid, and the button shows a dot', (tester) async {
    final typed = courseBoard([
      courseStep(1, category: 'introduction', inDeck: true, bin: 2, title: 'Hello', repetition: 'once'),
      courseStep(2, category: 'introduction', graduated: true, bin: 8, title: 'Alphabet', repetition: 'drill'),
      courseStep(4, category: 'phonology', inDeck: true, bin: 1, title: 'Vowels', repetition: 'drill'),
    ]);
    await pumpScreen(tester, FakeCourseService(boards: {'en-it': typed}));
    List<int> shown() => [for (final t in tester.widgetList<TheoryDeckTile>(find.byType(TheoryDeckTile))) t.step.id];
    final dot = find.descendant(
      of: find.byKey(TheoryCardsScreen.filterButtonKey),
      matching: find.byKey(FloatingRoundButton.badgeKey),
    );
    expect(dot, findsNothing);

    await tester.tap(find.byKey(TheoryCardsScreen.filterButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('2 from 3'), findsNothing);
    expect(find.text('3 from 3'), findsOneWidget);

    // A subject off.
    await tester.tap(find.byKey(RulesFilterSheet.subjectKey(TheoryCardTopic.phonology)));
    await tester.pumpAndSettle();
    expect(shown(), [1, 2]);
    expect(find.text('2 from 3'), findsOneWidget);
    expect(find.text('2 flashcards'), findsOneWidget, reason: 'the title bar counts what shows');
    await tester.tap(find.byKey(RulesFilterSheet.subjectKey(TheoryCardTopic.phonology)));
    await tester.pumpAndSettle();

    // A type off.
    await tester.tap(find.byKey(RulesFilterSheet.typeKey(RuleType.once)));
    await tester.pumpAndSettle();
    expect(shown(), [2, 4]);
    await tester.tap(find.byKey(RulesFilterSheet.typeKey(RuleType.once)));
    await tester.pumpAndSettle();

    // The search, on the title.
    await tester.enterText(find.byKey(RulesFilterSheet.searchKey), 'vow');
    await tester.pumpAndSettle();
    expect(shown(), [4]);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(shown(), [4]);
    expect(dot, findsOneWidget);
  });

  testWidgets('a filter that leaves no card says so', (tester) async {
    await pumpScreen(tester, FakeCourseService(boards: {'en-it': board}));
    await tester.tap(find.byKey(TheoryCardsScreen.filterButtonKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(RulesFilterSheet.searchKey), 'zzz');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryDeckTile), findsNothing);
    expect(find.byKey(const ValueKey<String>(TheoryCardsScreen.noMatchKey)), findsOneWidget);
    expect(find.byKey(TheoryCardsScreen.filterButtonKey), findsOneWidget);
  });

  testWidgets('a small card turns when dragged sideways: the same topic, its key where the title was, no rule', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c')});
    await pumpScreen(tester, service);
    final tile = find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(1)));
    Finder shown(Finder what) => find.descendant(of: tile, matching: what).hitTestable();
    expect(shown(find.text('Hello')), findsOneWidget);
    expect(shown(find.text('The language')), findsOneWidget);
    expect(shown(find.text('ciao')), findsNothing);
    final titleBottom = tester.getRect(shown(find.text('Hello'))).bottom;

    await tester.drag(tile, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(shown(find.text('ciao')), findsOneWidget, reason: 'the back: the key');
    expect(shown(find.text('The language')), findsOneWidget, reason: 'the same topic label');
    expect(shown(find.text('Hello')), findsNothing);
    expect(find.descendant(of: tile, matching: find.textContaining('Use lo')), findsNothing, reason: 'no explanation on a small card');
    expect(tester.getRect(shown(find.text('ciao'))).bottom, closeTo(titleBottom, 3), reason: 'where the title is on the front');
    expect(find.byType(CardStackView), findsNothing, reason: 'a drag opens nothing');

    await tester.tap(find.byKey(const ValueKey<String>(CardsViewButton.buttonKey)));
    await tester.pumpAndSettle();
    expect(shown(find.text('Hello')), findsOneWidget, reason: 'its front again');
  });

  testWidgets('a small card takes more of its topic\'s colours with every bin, all of them once graduated', (tester) async {
    expect(TheoryDeckTile.strength(courseStep(1, inDeck: true, bin: 0)), TheoryDeckTile.strength(courseStep(1, inDeck: true, bin: 1)));
    final strengths = [for (var bin = 1; bin < TheoryDeckTile.graduationBin; bin++) TheoryDeckTile.strength(courseStep(1, inDeck: true, bin: bin))];
    expect(strengths.first, lessThan(0.2), reason: 'subtle at first');
    for (var i = 1; i < strengths.length; i++) {
      expect(strengths[i], greaterThan(strengths[i - 1]));
    }
    expect(strengths.last, lessThan(1));
    expect(TheoryDeckTile.strength(courseStep(1, graduated: true, bin: 8)), 1);

    await pumpScreen(tester, FakeCourseService(boards: {'en-it': board}));
    double art(int id) => tester
        .widget<Opacity>(find
            .descendant(
              of: find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(id))),
              matching: find.byKey(const ValueKey<String>(TheoryDeckTile.artKey)),
            )
            .first)
        .opacity;
    expect(art(4), lessThan(art(1)), reason: 'bin 1 fainter than bin 2');
    expect(art(2), 1, reason: 'graduated');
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
    expect(ids().take(2), [2, 4], reason: 'the tapped card, then the next');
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

  testWidgets('no chapters: the cards of every topic and level are all shown, one grid', (tester) async {
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([
        courseStep(1, category: 'introduction', inDeck: true, title: 'Hello'),
        courseStep(2, category: 'introduction', inDeck: true, title: 'Alphabet'),
        courseStep(3, category: 'introduction', graduated: true, title: 'Gender'),
        courseStep(4, category: 'phonology', inDeck: true, title: 'Vowels'),
        courseStep(5, category: 'phonology', inDeck: true, title: 'Stress'),
        courseStep(6, category: 'phonology', inDeck: true, title: 'Consonants'),
        courseStep(7, cefr: 'A2', category: 'phonology', inDeck: true, title: 'Long vowels'),
        courseStep(8, cefr: 'A2', category: 'phonology', locked: true, title: 'Not yet'),
        courseStep(9, cefr: 'A2', category: 'phonology', locked: true, title: 'Nor this'),
      ]),
    });
    await pumpScreen(tester, service);
    expect(find.byType(TheoryDeckTile), findsNWidgets(7));
    for (final title in ['Hello', 'Alphabet', 'Gender', 'Vowels', 'Stress', 'Consonants', 'Long vowels']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('7 flashcards'), findsOneWidget);
    // Rows of three, straight on: the fourth card starts the second row, one gap under the first.
    final first = tester.getRect(find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(1))));
    final fourth = tester.getRect(find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(4))));
    expect(fourth.left, first.left);
    expect(fourth.top - first.bottom, 10);
  });

  testWidgets('nothing learned yet: the cards open to learn show, the first stop\'s, and no later one', (tester) async {
    final service = FakeCourseService(
      boards: {
        'en-it': courseBoard([
          courseStep(1, category: 'introduction', title: 'Hello'),
          courseStep(2, category: 'introduction', title: 'Alphabet'),
          courseStep(3, category: 'introduction', title: 'Gender'),
          courseStep(4, category: 'phonology', title: 'Vowels'),
          courseStep(5, category: 'phonology', title: 'Stress'),
          courseStep(6, category: 'phonology', title: 'Consonants'),
        ]),
      },
      cards: {1: _card(1, 'ciao'), 2: _card(2, 'a · b · c'), 3: _card(3, 'il · la')},
    );
    await pumpScreen(tester, service);

    expect(find.byKey(const ValueKey<String>(TheoryCardsScreen.emptyKey)), findsNothing);
    final tiles = find.byType(TheoryDeckTile);
    expect([for (final t in tester.widgetList<TheoryDeckTile>(tiles)) t.step.id], [1, 2, 3]);
    expect(find.text('Vowels'), findsNothing, reason: 'the next stop is not open yet');
    expect(service.reviewCalls.single['card_ids'], [1, 2, 3]);

    // An open card opens to its full card like a learned one.
    await tester.tap(find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(2))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(CardStackView.viewKey)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no card to show yet: the empty note, and its button opens Learn', (tester) async {
    var opened = 0;
    final service = FakeCourseService(boards: {
      'en-it': courseBoard([for (var i = 1; i <= 3; i++) courseStep(i, hasCard: false)]),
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
    expect(find.byType(TheoryDeckTile), findsNWidgets(3));
  });

  testWidgets('while the keys load the tile shows its title, and on its back a pulse where the key goes', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {1: _card(1, 'ciao')});
    service.heldReview = Completer<void>();
    await pumpScreen(tester, service, settle: false);
    await tester.pump();
    await tester.pump();

    expect(find.text('Hello'), findsOneWidget);
    await tester.drag(find.byKey(ValueKey<String>(TheoryDeckTile.tileKey(1))), const Offset(-60, 0));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16)); // the turn; the pulse never settles
    }
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.keyPlaceholderKey)), findsOneWidget);

    service.heldReview!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>(TheoryDeckTile.keyPlaceholderKey)), findsNothing);
    expect(find.text('ciao'), findsOneWidget);
  });

  /// The key each small card has for its back.
  Map<int, String?> keys(WidgetTester tester) => {
        for (final tile in tester.widgetList<TheoryDeckTile>(find.byType(TheoryDeckTile)))
          tile.step.id: tile.card?.content.key,
      };

  testWidgets('the keys of kept cards show at once; only the other cards are asked', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {2: _card(2, 'a · b · c')})
      ..keptBodies.addAll({1: _card(1, 'ciao'), 4: _card(4, 'a e i o u')})
      ..heldReview = Completer<void>();
    await pumpScreen(tester, service, settle: false);
    await tester.pump();
    await tester.pump();
    expect(keys(tester), {1: 'ciao', 2: null, 4: 'a e i o u'});
    service.heldReview!.complete();
    await tester.pumpAndSettle();
    expect(service.reviewCalls.single['card_ids'], [2]);
    expect(keys(tester), {1: 'ciao', 2: 'a · b · c', 4: 'a e i o u'});
  });

  testWidgets('with every request failing: the kept board and cards, no request for the others; a kept card opens, '
      'another one says it did not load', (tester) async {
    final service = FakeCourseService()
      ..kept['en-it'] = board
      ..keptBodies[1] = _card(1, 'ciao')
      ..boardError = NetworkException('offline')
      ..reviewError = NetworkException('offline')
      ..cardError = NetworkException('offline');
    await pumpScreen(tester, service);
    expect(find.byType(TheoryDeckTile), findsNWidgets(3));
    expect(keys(tester), {1: 'ciao', 2: null, 4: null});
    expect(service.reviewCalls, isEmpty);
    expect(tester.widgetList<TheoryDeckTile>(find.byType(TheoryDeckTile)).any((tile) => tile.pending), isFalse,
        reason: 'nothing is on its way');

    await tester.tap(find.text('Hello'));
    await tester.pumpAndSettle();
    final opened = find.byKey(const ValueKey<String>('1|false|true'));
    expect(find.descendant(of: opened, matching: find.byType(TheoryFlipCard)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Alphabet'));
    await tester.pumpAndSettle();
    final other = find.byKey(const ValueKey<String>('2|false|false'));
    expect(find.descendant(of: other, matching: find.byKey(const ValueKey<String>(TheoryCardPreview.failedKey))),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  test("while the API's board is on its way a card not kept counts as coming, until its key is there", () async {
    final service = FakeCourseService(boards: {'en-it': board}, cards: {2: _card(2, 'a · b · c')})
      ..kept['en-it'] = board
      ..holdBoard('en', 'it');
    final controller = TheoryCardsController(service: service, mayFetch: (_) async => true);
    addTearDown(controller.dispose);
    final seen = <String>{};
    controller.addListener(() {
      if (controller.course.board == null) return;
      seen.add(controller.cardOf(2) != null ? 'key' : controller.keyPending(2) ? 'coming' : 'failed');
    });
    final load = controller.course.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'it');
    await pumpEventQueue();
    expect(seen, {'coming'});
    expect(service.reviewCalls, isEmpty);
    service.releaseBoard('en', 'it', board);
    await load;
    await pumpEventQueue();
    expect(seen, {'coming', 'key'});
  });

  test('a lesson left waiting since the board came: the cards not kept are not asked', () async {
    final service = FakeCourseService(boards: {'en-it': board})..keptBodies[1] = _card(1, 'ciao');
    final answers = [true, false]; // for the board, then for the cards
    final controller = TheoryCardsController(service: service, mayFetch: (_) async => answers.removeAt(0));
    addTearDown(controller.dispose);
    await controller.course.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'it');
    await pumpEventQueue();
    expect(controller.course.boardIsFresh, isTrue);
    expect(answers, isEmpty);
    expect(service.reviewCalls, isEmpty);
    expect(controller.cardOf(1), isNotNull);
    expect(controller.keyPending(2), isFalse);
  });

  testWidgets('a board that did not load says so, with a retry', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board})..boardError = Exception('offline');
    await pumpScreen(tester, service);
    expect(find.byKey(const ValueKey<String>(TheoryCardsScreen.failedKey)), findsOneWidget);

    service.boardError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(TheoryDeckTile), findsNWidgets(3));
  });

  testWidgets('under Apple\'s floating tab bar the list scrolls on until its end clears the bar', (tester) async {
    final service = FakeCourseService(boards: {'en-it': board});
    Future<double> maxScroll(double bar) async {
      LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
      await pumpLocalizedApp(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(padding: EdgeInsets.only(bottom: bar)),
            child: TheoryCardsScreen(service: service),
          ),
        ),
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
        ],
        size: const Size(390, 120), // short: the grid runs past it
      );
      await tester.pumpAndSettle();
      return tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;
    }

    final without = await maxScroll(0);
    expect(await maxScroll(90), without + 90);
  });
}

