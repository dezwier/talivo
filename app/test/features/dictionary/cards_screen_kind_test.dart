import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/mock_api.dart';

final _user = User(
  id: 7,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  langLearning: 'it',
  createdAt: '2026-01-01T00:00:00Z',
);

Topic _deck(int id, String name, CardKind kind) => Topic(
      id: id,
      name: name,
      createdByUserId: 7,
      userTopicOwner: true,
      wordType: kind.apiValue,
    );

final _decks = [
  _deck(1, 'My words', CardKind.words),
  _deck(2, 'Other words', CardKind.words),
  _deck(3, 'My sentences', CardKind.sentences),
];

/// A saved Cards filter on [topicIds], as the app wrote it before Phrases.
String _savedFilter({
  required List<int> topicIds,
  required List<String> cardKinds,
  bool includeWithoutTopic = false,
}) =>
    jsonEncode({
      'v': 2,
      'topic_mode': 'subset',
      'topic_ids': topicIds,
      'include_without_topic': includeWithoutTopic,
      'card_kinds': cardKinds,
    });

void main() {
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  Future<CardsScreenHarness> open(WidgetTester tester, CardKind kind) async {
    final harness = CardsScreenHarness(kind: kind, user: _user, decks: _decks);
    addTearDown(harness.dispose);
    await harness.pump(tester, isCurrentTab: true);
    await pumpHubFrames(tester);
    return harness;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  for (final kind in CardKind.values) {
    testWidgets('the ${kind.name} screen asks for its own cards', (tester) async {
      await open(tester, kind);

      expect(api.listFilters, isNotEmpty);
      expect(api.listFilters.map((f) => f['card_kinds']).toSet(), {kind.apiValue});
      await close(tester);
    });

    testWidgets('the ${kind.name} filter sheet lists its own decks, and no dot shows for the kind', (tester) async {
      await open(tester, kind);
      expect(tester.widget<DictionaryFabButtons>(find.byType(DictionaryFabButtons)).filterActive, isFalse);

      await tester.tap(find.byTooltip('Filter'));
      await pumpHubFrames(tester);

      final sheet = tester.widget<FilterSheet>(find.byType(FilterSheet));
      expect(
        sheet.topics.map((t) => t.name),
        kind == CardKind.words ? ['My words', 'Other words'] : ['My sentences'],
      );
      final counts = api.requests.where((r) => r.url.path.endsWith('/concepts/count/total'));
      expect(counts.map((r) => r.url.queryParameters['kind']).toSet(), {kind.apiValue});
      final facets = api.requests.where((r) => r.url.path.endsWith('/facet-counts'));
      expect(facets, isNotEmpty);
      for (final request in facets) {
        final config = (jsonDecode(request.body) as Map<String, dynamic>)['filter_config'] as Map<String, dynamic>;
        expect(config['card_kinds'], kind.apiValue);
      }
      await close(tester);
    });
  }

  testWidgets("a filter saved before Phrases keeps its decks in Words, not its kind", (tester) async {
    SharedPreferences.setMockInitialValues({
      'cards_filter_sheet_v1_7_it': _savedFilter(topicIds: [2, 3], cardKinds: ['sentences']),
    });
    await open(tester, CardKind.words);

    expect(api.listFilters.last['card_kinds'], 'words');
    expect(api.listFilters.last['topic_ids'], '2');
    await close(tester);
  });

  testWidgets('a filter saved on sentence decks only shows every words deck, not only cards without one', (tester) async {
    SharedPreferences.setMockInitialValues({
      'cards_filter_sheet_v1_7_it': _savedFilter(
        topicIds: [3],
        cardKinds: ['sentences'],
        includeWithoutTopic: true,
      ),
    });
    await open(tester, CardKind.words);

    // Every deck and the cards without one: no topic filter ("" would be only the latter).
    expect(api.listFilters.last['topic_ids'], isNull);
    expect(api.listFilters.last['include_without_topic'], isTrue);
    await close(tester);
  });

  testWidgets('Phrases does not read the filter of Words', (tester) async {
    SharedPreferences.setMockInitialValues({
      'cards_filter_sheet_v1_7_it': _savedFilter(topicIds: [1], cardKinds: ['words']),
    });
    await open(tester, CardKind.sentences);

    expect(api.listFilters.last['card_kinds'], 'sentences');
    expect(api.listFilters.last['include_without_topic'], isTrue);
    await close(tester);
  });

  for (final kind in CardKind.values) {
    testWidgets('a word being made shows in Words only: ${kind.name}', (tester) async {
      final harness = await open(tester, kind);
      harness.cardProcessing.registerPendingCreation(PendingCardSnapshot(
        conceptId: 99,
        userId: 7,
        kind: CardKind.words,
        conceptTerm: 'pending word',
        languagesToShow: const ['en', 'it'],
      ));
      harness.pendingCardsRefresh.notifyRegisterPendingChrome(harness.cardProcessing.chromeFor(99)!);
      await tester.pump();

      final shown = tester
          .widgetList<WordCardTile>(find.byType(WordCardTile))
          .map((tile) => tile.item.conceptId);
      expect(shown, kind == CardKind.words ? contains(99) : isNot(contains(99)));
      await close(tester);
    });
  }
}
