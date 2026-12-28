import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/kind_picker_row.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_decks_browser_cache.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

Topic _deck({
  String name = 'My words',
  int createdBy = 7,
  bool? firstOwner = true,
  String visibility = 'private',
  bool coOwner = true,
}) =>
    Topic(
      id: 1,
      name: name,
      createdByUserId: createdBy,
      userTopicOwner: coOwner,
      userIsFirstTopicOwner: firstOwner,
      visibility: visibility,
      wordType: 'words',
    );

final _admin = User(
  id: 7,
  username: 'admin',
  email: 'admin@example.com',
  langNative: 'en',
  langLearning: 'it',
  isAdmin: true,
  createdAt: '2026-01-01T00:00:00Z',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();
  setUpAll(loadRoboto);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    TopicDecksBrowserCache.clear();
  });

  /// Opens the deck drawer of [deck] and its settings sheet.
  Future<CardsScreenHarness> openSettings(WidgetTester tester, Topic deck, {User? user}) async {
    api.decks = [deck.toJson()];
    final harness = CardsScreenHarness(user: user ?? createTestUser, decks: [deck]);
    addTearDown(harness.dispose);
    await harness.pump(
      tester,
      size: const Size(400, 1400),
      home: Scaffold(body: TopicDrawer(topic: deck, currentUser: user ?? createTestUser)),
    );
    await tester.tap(find.byTooltip('Topic settings'));
    await tester.pumpAndSettle();
    return harness;
  }

  Future<void> chooseSentencesAndSave(WidgetTester tester) async {
    await tester.tap(find.descendant(of: find.byType(KindPickerRow), matching: find.text('Phrases')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await pumpHubFrames(tester);
  }

  List<String> writes() => [
        for (final r in api.requests)
          if (r.method == 'PUT' || r.url.path.endsWith('/move-kind')) '${r.method} ${r.url.path}',
      ];

  testWidgets('the first owner can pick the subject', (tester) async {
    await openSettings(tester, _deck());

    expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).enabled, isTrue);
    expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).value, CardKind.words);
    await closeApp(tester);
  });

  testWidgets('a co-owner cannot, an admin who co-owns can', (tester) async {
    await openSettings(tester, _deck(createdBy: 3, firstOwner: false));
    expect(find.byType(KindPickerRow), findsNothing);
    await closeApp(tester);

    await openSettings(tester, _deck(createdBy: 3, firstOwner: false), user: _admin);
    expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).enabled, isTrue);
    await closeApp(tester);
  });

  testWidgets('an admin who does not co-own the deck can move it, without editing it', (tester) async {
    api.movePlan = {'moved_cards': 2, 'dropped_cards': 0, 'left_decks': <Object>[]};
    await openSettings(tester, _deck(createdBy: 3, firstOwner: false, coOwner: false), user: _admin);
    expect(find.byType(TextField), findsNothing);

    await chooseSentencesAndSave(tester);
    await tester.tap(find.text('Move'));
    await pumpHubFrames(tester);

    expect(api.bodiesTo('/topics/1/move-kind').last, {'kind': 'sentences', 'dry_run': false});
    expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
    expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).value, CardKind.sentences);
    await closeApp(tester);
  });

  testWidgets('a level deck has no picker', (tester) async {
    await openSettings(tester, _deck(name: 'A1 Vocab', visibility: 'public'), user: _admin);

    expect(find.byType(KindPickerRow), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a vocab pack has no picker, also for an admin', (tester) async {
    await openSettings(tester, _deck(name: 'A1.3 Vocab', visibility: 'public'), user: _admin);

    expect(find.byType(KindPickerRow), findsNothing);
    await closeApp(tester);
  });

  testWidgets('saving the other subject asks with the counts and moves only on Move', (tester) async {
    api.movePlan = {
      'moved_cards': 3,
      'dropped_cards': 1,
      'left_decks': [
        {'topic_id': 5, 'name': 'E', 'cards': 1},
      ],
    };
    final harness = await openSettings(tester, _deck());
    final refreshes = harness.userCardsRefresh.generation;
    TopicDecksBrowserCache.writePrivate(7, CardKind.sentences, (decks: [], total: 0, offset: 0, hasMore: false));

    // A card still being made for this deck.
    harness.cardProcessing.registerPendingCreation(PendingCardSnapshot(
      conceptId: 61,
      kind: CardKind.words,
      conceptTerm: 'house',
      languagesToShow: const ['en'],
      topics: [
        {'id': 1, 'name': 'My words'},
      ],
    ));

    await chooseSentencesAndSave(tester);

    expect(find.text('3 cards move'), findsOneWidget);
    expect(find.text('1 card is not yours to move and leaves this deck'), findsOneWidget);
    expect(find.text('1 card leaves E'), findsOneWidget);
    expect(api.bodiesTo('/topics/1/move-kind'), [
      {'kind': 'sentences', 'dry_run': true},
    ]);
    expect(writes(), ['POST /api/v1/topics/1/move-kind']);

    await tester.tap(find.text('Move'));
    await pumpHubFrames(tester);

    expect(api.bodiesTo('/topics/1/move-kind').last, {'kind': 'sentences', 'dry_run': false});
    expect(writes().skip(1), ['PUT /api/v1/topics/1', 'POST /api/v1/topics/1/move-kind']);
    expect(harness.userCardsRefresh.generation, greaterThan(refreshes));
    expect(TopicDecksBrowserCache.privateFor(7, CardKind.sentences), isNull);
    expect(harness.cardProcessing.pendingConceptIdsOf(CardKind.words), isEmpty);
    expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).value, CardKind.sentences);
    await closeApp(tester);
  });

  testWidgets('cancelling the question changes nothing', (tester) async {
    api.movePlan = {'moved_cards': 3, 'dropped_cards': 0, 'left_decks': <Object>[]};
    await openSettings(tester, _deck());

    await chooseSentencesAndSave(tester);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancel')));
    await pumpHubFrames(tester);

    expect(api.bodiesTo('/topics/1/move-kind'), [
      {'kind': 'sentences', 'dry_run': true},
    ]);
    expect(writes(), ['POST /api/v1/topics/1/move-kind']);
    await closeApp(tester);
  });

  testWidgets('a refused move says why and saves nothing', (tester) async {
    await openSettings(tester, _deck());

    await chooseSentencesAndSave(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('not mocked'), findsOneWidget);
    expect(writes(), ['POST /api/v1/topics/1/move-kind']);
    await closeApp(tester);
  });
}
