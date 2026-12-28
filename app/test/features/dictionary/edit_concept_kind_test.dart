import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/kind_picker_row.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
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

  CardsScreenHarness harnessFor({User? user}) {
    final harness = CardsScreenHarness(
      user: user ?? createTestUser,
      decks: [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'My sentences', CardKind.sentences)],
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
    Future<CardsScreenHarness> openEditor(WidgetTester tester, PairedDictionaryItem item, {User? user}) async {
      final harness = harnessFor(user: user);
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
      expect(saved.body, contains('"topic_ids":[]'));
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
