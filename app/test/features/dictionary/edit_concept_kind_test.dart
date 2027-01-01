import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/kind_picker_row.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/concept_edit_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/fake_connectivity.dart';
import '../../support/mock_api.dart';

PairedDictionaryItem _card({int owner = 7, List<int> decks = const [1]}) => PairedDictionaryItem(
      conceptId: 4,
      userId: owner,
      kind: CardKind.words,
      conceptTerm: 'house',
      cards: const [],
      topics: [
        for (final id in decks) {'id': id, 'name': 'deck $id', 'icon': null},
      ],
    );

final _admin = User(
  id: 9,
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
  });

  CardsScreenHarness harnessFor({User? user, FakeConnectivity? connectivity}) {
    final harness = CardsScreenHarness(
      user: user ?? createTestUser,
      decks: [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'My sentences', CardKind.sentences)],
      connectivity: connectivity,
    );
    addTearDown(harness.dispose);
    return harness;
  }

  /// The providers alone, for the tests without widgets.
  Future<(AuthProvider, TopicsProvider)> signIn() async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
    final decks = [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'My sentences', CardKind.sentences)];
    final topics = TopicsProvider(auth, fetchTopics: ({int? userId}) async => decks);
    addTearDown(topics.dispose);
    await Future<void>.delayed(Duration.zero);
    return (auth, topics);
  }

  group('screen', () {
    Future<CardsScreenHarness> openEditor(WidgetTester tester, PairedDictionaryItem item,
        {User? user, FakeConnectivity? connectivity}) async {
      final harness = harnessFor(user: user, connectivity: connectivity);
      await harness.pump(
        tester,
        size: const Size(400, 1400),
        home: Scaffold(body: EditConceptScreen(item: item, scrollController: ScrollController())),
      );
      return harness;
    }

    testWidgets('the creator and an admin can pick the subject, others not', (tester) async {
      await openEditor(tester, _card());
      expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).enabled, isTrue);
      await closeApp(tester);

      await openEditor(tester, _card(owner: 3), user: _admin);
      expect(tester.widget<KindPickerRow>(find.byType(KindPickerRow)).enabled, isTrue);
      await closeApp(tester);

      await openEditor(tester, _card(owner: 3));
      expect(find.byType(KindPickerRow), findsNothing);
      await closeApp(tester);
    });

    testWidgets('without a connection, Save and the AI image start nothing and what was typed stays', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final connectivity = FakeConnectivity();
      await openEditor(tester, _card(), connectivity: connectivity);
      await tester.enterText(find.widgetWithText(TextField, 'house'), 'home');
      await tester.pump();
      connectivity.online = false;
      await pumpHubFrames(tester);
      api.requests.clear();

      for (final button in [find.byIcon(Icons.auto_awesome), find.text('Save')]) {
        await tester.ensureVisible(button);
        await tester.tap(button);
        await pumpHubFrames(tester);
        expect(api.requests, isEmpty, reason: '$button');
        expect(find.text(l10n.offlineReconnectToContinue), findsOneWidget, reason: '$button');
        expect(find.byType(EditConceptScreen), findsOneWidget);
        expect(find.widgetWithText(TextField, 'home'), findsOneWidget);
        ScaffoldMessenger.of(tester.element(find.byType(EditConceptScreen))).clearSnackBars();
        await pumpHubFrames(tester);
      }
      await closeApp(tester);
    });

    testWidgets('without a connection, Delete card asks and deletes nothing', (tester) async {
      final connectivity = FakeConnectivity();
      await openEditor(tester, _card(), connectivity: connectivity);
      connectivity.online = false;
      await pumpHubFrames(tester);
      api.requests.clear();
      await tester.ensureVisible(find.text('Delete card'));
      await tester.tap(find.text('Delete card'));
      await pumpHubFrames(tester);
      expect(find.text(lookupAppLocalizations(const Locale('en')).offlineReconnectToContinue), findsOneWidget);
      expect(find.byType(DeleteDictionaryDialog), findsNothing);
      expect(find.byType(EditConceptScreen), findsOneWidget);
      expect(api.requests, isEmpty);
      await closeApp(tester);
    });

    testWidgets('Save asks, moves, and saves the card without its old deck', (tester) async {
      api.movePlan = {
        'moved_cards': 1,
        'dropped_cards': 0,
        'left_decks': [
          {'topic_id': 1, 'name': 'My words', 'cards': 1},
        ],
      };
      await openEditor(tester, _card());

      await tester.tap(find.descendant(of: find.byType(KindPickerRow), matching: find.text('Phrases')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await pumpHubFrames(tester);

      expect(find.text('Move this card to Phrases?'), findsOneWidget);
      expect(find.text('1 card leaves My words'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);

      await tester.tap(find.text('Move'));
      await pumpHubFrames(tester);

      expect(api.bodiesTo('/concepts/4/move-kind'), [
        {'kind': 'sentences', 'dry_run': true},
        {'kind': 'sentences', 'dry_run': false},
      ]);
      final saved = api.requests.singleWhere((r) => r.method == 'PUT');
      final move = api.requests.lastIndexWhere((r) => r.url.path.endsWith('/move-kind'));
      expect(move, lessThan(api.requests.indexOf(saved)));
      expect(saved.body, contains('"topic_ids":[]'));
      await closeApp(tester);
    });
  });

  group('screen, saved from a list', () {
    final card = PairedDictionaryItem(
      conceptId: 4,
      userId: 7,
      kind: CardKind.words,
      conceptTerm: 'house',
      cards: [
        DictionaryCard(
          id: 40,
          conceptId: 4,
          languageCode: 'it',
          translation: 'casa',
          scriptTexts: [
            DictionaryCardScriptText(
              scriptCode: 'latn',
              scriptName: 'Latin',
              scriptType: 'alphabet',
              isDefault: true,
              learningOrder: 0,
              text: 'casa',
            ),
          ],
        ),
      ],
    );

    /// How many requests preceded each word to the Learn screens that the cards changed.
    late List<int> learnTold;

    /// Opens the editor as the lists do, and notes how many requests preceded each reload.
    Future<List<int>> openFromList(WidgetTester tester) async {
      final harness = harnessFor();
      final reloads = <int>[];
      learnTold = [];
      harness.userCardsRefresh.addListener(() => learnTold.add(api.requests.length));
      harness.pendingCardsRefresh.attach(
        CardKind.sentences,
        PendingCardsListCallbacks(
          onConceptReady: (_) async {},
          onConceptPartialUpdate: (_) async {},
          onRegisterPendingChrome: (_) {},
          onCardsMoved: () async => reloads.add(api.requests.length),
        ),
      );
      await harness.pump(
        tester,
        size: const Size(400, 1400),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editConceptWithFeedback(
                context,
                card,
                onDelete: (item) => confirmAndDeleteConcept(context, item, userId: 7),
                refresh: () async {},
              ),
              child: const Text('edit'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(KindPickerRow), matching: find.text('Phrases')));
      await tester.pump();
      return reloads;
    }

    testWidgets('the lists load again after the card is saved and after its words are generated', (tester) async {
      api.movePlan = {'moved_cards': 1, 'dropped_cards': 0, 'left_decks': <Object>[]};
      final reloads = await openFromList(tester);
      await tester.enterText(find.widgetWithText(TextField, 'house'), 'home');
      await tester.pump();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await pumpHubFrames(tester);
      await tester.tap(find.text('Move'));
      await pumpHubFrames(tester);

      final put = api.requests.indexWhere((r) => r.method == 'PUT');
      final generate = api.requests.indexWhere((r) => r.url.path.endsWith('/lemma/generate'));
      expect(put, isNonNegative);
      expect(generate, greaterThan(put));
      expect(reloads.where((at) => at > put), isNotEmpty);
      expect(reloads.last, greaterThan(generate));
      expect(learnTold.where((at) => at > put && at <= generate), isNotEmpty);
      expect(learnTold.last, greaterThan(generate));
      await closeApp(tester);
    });

    testWidgets('a deleted card is told to the Learn screens', (tester) async {
      await openFromList(tester);
      await tester.ensureVisible(find.text('Delete card'));
      await tester.tap(find.text('Delete card'));
      await pumpHubFrames(tester);
      expect(learnTold, isEmpty);
      await tester.tap(find.descendant(of: find.byType(DeleteDictionaryDialog), matching: find.byType(FilledButton)));
      await pumpHubFrames(tester);
      expect(api.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(learnTold, hasLength(1));
      await closeApp(tester);
    });

    testWidgets('Cancel on the question writes and reloads nothing', (tester) async {
      api.movePlan = {'moved_cards': 1, 'dropped_cards': 0, 'left_decks': <Object>[]};
      final reloads = await openFromList(tester);
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await pumpHubFrames(tester);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancel')));
      await pumpHubFrames(tester);

      expect(api.bodiesTo('/concepts/4/move-kind'), [
        {'kind': 'sentences', 'dry_run': true},
      ]);
      expect(api.requests.where((r) => r.method == 'PUT'), isEmpty);
      expect(reloads, isEmpty);
      await closeApp(tester);
    });
  });

  test('a card that moved to the other subject leaves the list instead of coming back', () async {
    final (auth, _) = await signIn();
    final words = DictionaryController(auth, kind: CardKind.words);
    addTearDown(words.dispose);
    api.concept = {'id': 4, 'kind': 'sentences', 'term': 'house', 'topic_ids': <int>[]};

    expect(await words.refreshConceptItem(4), isFalse);
    expect(words.filteredItems, isEmpty);
  });
}
