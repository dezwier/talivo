import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/dictionary_cards_drawer.dart';
import 'package:archipelago/src/common_widgets/kind_move_coordinator.dart';
import 'package:archipelago/src/features/create/domain/selected_image_data.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_cards_button.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_selection_card.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_content.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

/// A 1x1 image.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Every way the learner's cards change makes the Cards lists kept on the device due.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();
  setUpAll(loadRoboto);

  late int before;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    api.decks = [ownDeck(1, 'My words', CardKind.words).toJson()];
    api.dictionaryItems = [
      {
        'concept_id': 4,
        'user_id': 7,
        'kind': 'words',
        'concept_term': 'house',
        'lemmas': [
          for (final (id, language, text) in [(40, 'en', 'house'), (41, 'it', 'casa')])
            {
              'id': id,
              'concept_id': 4,
              'language_code': language,
              'translation': text,
              'script_texts': [
                {'script_code': 'latn', 'script_name': 'Latin', 'is_default': true, 'text': text},
              ],
            },
        ],
        'topics': [
          {'id': 1, 'name': 'My words', 'icon': null},
        ],
      },
    ];
    api.concept = {'id': 4, 'kind': 'words', 'user_id': 7, 'term': 'home', 'topic_ids': <int>[1]};
  });

  void startCounting() => before = CardsListStore.changes.value;
  Matcher marked() => greaterThan(before);

  Future<int?> dueSince(int userId) async =>
      (await SharedPreferences.getInstance()).getInt('cards_lists_due_v1_$userId');

  Future<void> editTheCard(WidgetTester tester) async {
    await pumpHubFrames(tester);
    await tester.enterText(find.widgetWithText(TextField, 'house').first, 'home');
    await tester.pump();
    await tester.ensureVisible(find.text('Save'));
    startCounting();
    await tester.tap(find.text('Save'));
    await pumpHubFrames(tester);
    expect(api.requests.where((r) => r.method == 'PUT'), isNotEmpty);
    expect(CardsListStore.changes.value, marked());
    expect(await dueSince(7), isNotNull);
  }

  Future<void> openCard(WidgetTester tester) async {
    final harness = CardsScreenHarness(user: createTestUser, decks: [ownDeck(1, 'My words', CardKind.words)]);
    addTearDown(harness.dispose);
    await harness.pump(tester, size: const Size(400, 1400), isCurrentTab: true);
    await pumpHubFrames(tester);
    await tester.tap(find.byType(WordCardTile).first);
    await pumpHubFrames(tester);
  }

  testWidgets('an edit in the Cards tab', (tester) async {
    await openCard(tester);
    tester.widget<DictionaryItemWidget>(find.byType(DictionaryItemWidget).first).onEditPressed();
    await editTheCard(tester);
    await closeApp(tester);
  });

  testWidgets('a delete in the Cards tab', (tester) async {
    await openCard(tester);
    tester.widget<DictionaryItemWidget>(find.byType(DictionaryItemWidget).first).onDelete!();
    await pumpHubFrames(tester);
    startCounting();
    await tester.tap(find.descendant(of: find.byType(DeleteDictionaryDialog), matching: find.byType(FilledButton)));
    await pumpHubFrames(tester);
    expect(CardsListStore.changes.value, marked());
    await closeApp(tester);
  });

  for (final (name, drawer) in [
    ('the Profile deck drawer', TopicDrawer(topic: ownDeck(1, 'My words', CardKind.words), currentUser: createTestUser)),
    (
      'the cards drawer',
      DictionaryCardsDrawer(title: 'Cards', currentUser: createTestUser, topicIds: const [1], canEditCards: true)
    ),
  ]) {
    testWidgets('an edit in $name', (tester) async {
      await openWithDecks(
          tester, CardKind.words, ChangeNotifierProvider(create: (_) => UserNotificationStore(), child: Scaffold(body: drawer)));
      await pumpHubFrames(tester);
      final content = tester.widget<DictionaryItemsDrawerContent>(find.byType(DictionaryItemsDrawerContent));
      content.onEdit(content.items.single, null);
      await editTheCard(tester);
      await closeApp(tester);
    });
  }

  testWidgets('a card made, and again when its words are', (tester) async {
    await openWithDecks(tester, CardKind.words, const Scaffold(body: GenerateFlashcardsScreen(kind: CardKind.words)));
    final card = tester.widget<CreateSelectionCard>(find.byType(CreateSelectionCard));
    card.controller.setSlotImage(0, SelectedImageData(bytes: _png, filename: 'cane.png'));
    card.termController.text = 'cane';
    await tester.pump();
    await tester.ensureVisible(find.byType(CreateCardsButton));
    startCounting();
    await tester.tap(find.byType(CreateCardsButton));
    await pumpHubFrames(tester);
    expect(CardsListStore.changes.value, greaterThanOrEqualTo(before + 2), reason: 'made, and its words done');
    await closeApp(tester);
  });

  for (final isDeck in [false, true]) {
    testWidgets('a ${isDeck ? 'deck' : 'card'} moved to the other subject', (tester) async {
      api.movePlan = {'moved_cards': 1, 'dropped_cards': 0, 'left_decks': <Object>[]};
      late BuildContext context;
      await openWithDecks(
        tester,
        CardKind.words,
        Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      );
      startCounting();
      final moved = isDeck
          ? moveDeckToKind(context, ownDeck(1, 'My words', CardKind.words), CardKind.sentences)
          : moveCardToKind(context, 4, CardKind.sentences);
      await pumpHubFrames(tester);
      expect(await moved, isTrue);
      expect(CardsListStore.changes.value, marked());
      await closeApp(tester);
    });
  }

  test("a change of someone else's card makes the lists of the one signed in due", () async {
    UserCardsDataRefreshNotifier(signedInUserId: () => 7).request(userId: 3);
    await pumpEventQueue();
    expect(await dueSince(7), isNotNull);
    expect(await dueSince(3), isNull);
  });

  test('a deck followed, unfollowed or changed; not the same decks loaded again', () async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
    var decks = [ownDeck(1, 'My words', CardKind.words)];
    final topics = TopicsProvider(auth, fetchTopics: ({int? userId}) async => [...decks]);
    addTearDown(topics.dispose);
    await topics.whenFirstLoadCompleted;

    Future<bool> refreshMarks(List<Topic> next) async {
      decks = next;
      startCounting();
      await topics.refresh();
      return CardsListStore.changes.value > before;
    }

    final own = ownDeck(1, 'My words', CardKind.words);
    final followed = ownDeck(2, 'Followed', CardKind.words);
    expect(await refreshMarks([own]), isFalse);
    expect(await refreshMarks([own, followed]), isTrue);
    expect(await refreshMarks([followed, own]), isFalse);
    expect(await refreshMarks([own]), isTrue);
    expect(await refreshMarks([ownDeck(1, 'My words', CardKind.sentences)]), isTrue);
  });
}
