import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_tour_keys.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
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

final _wordDecks = [
  _deck(1, 'A1.1 Vocab', CardKind.words),
  _deck(2, 'My words', CardKind.words),
];

final _decks = [
  ..._wordDecks,
  _deck(3, 'A1.1 Phrases', CardKind.sentences),
  _deck(4, 'My sentences', CardKind.sentences),
];

/// A saved Learn filter on [topicIds].
String _savedFilter(List<int> topicIds) => jsonEncode({
      'v': 2,
      'topic_mode': 'subset',
      'topic_ids': topicIds,
      'include_without_topic': true,
    });

Set<int> _ids(Object? csv) => {
      for (final id in (csv as String? ?? '').split(','))
        if (id.isNotEmpty) int.parse(id),
    };

void main() {
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  /// [decks] is read at every load of the decks: change it and refresh to add one.
  Future<CardsScreenHarness> open(WidgetTester tester, CardKind kind, {List<Topic>? decks}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the hub waits for it forever
    final harness = CardsScreenHarness(kind: kind, user: _user, decks: decks ?? _decks);
    addTearDown(harness.dispose);
    harness.splashHold.setInitialPageReady(true); // as the home does before Learn shows
    await harness.pump(tester, learn: true, isCurrentTab: true);
    await pumpHubFrames(tester);
    return harness;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Set<int> lessonDecks() => _ids(api.filtersTo('/lessons/generate').last['topic_ids']);

  for (final kind in CardKind.values) {
    testWidgets('the ${kind.name} hub asks for its own lessons, bins and total', (tester) async {
      await open(tester, kind);

      for (final path in ['/lessons/generate', '/leitner-distribution']) {
        expect(api.filtersTo(path), isNotEmpty, reason: path);
        expect(api.filtersTo(path).map((f) => f['card_kinds']).toSet(), {kind.apiValue}, reason: path);
      }
      final totals = api.requests.where((r) => r.url.path.endsWith('/concepts/count/total'));
      expect(totals.map((r) => r.url.queryParameters['kind']).toSet(), {kind.apiValue});
      await close(tester);
    });

    testWidgets('the ${kind.name} filter sheet keeps to its own decks, and no dot shows for the kind', (tester) async {
      final harness = await open(tester, kind);
      expect(tester.widget<LessonStartWidget>(find.byType(LessonStartWidget)).filterActive, isFalse);
      api.requests.clear();

      final names = kind == CardKind.words ? ['A1.1 Vocab', 'My words'] : ['A1.1 Phrases', 'My sentences'];
      List<String> listed() =>
          [for (final topic in tester.widget<FilterSheet>(find.byType(FilterSheet)).topics) topic.name];

      await tester.tap(find.byTooltip('Filters'));
      await pumpHubFrames(tester);
      expect(listed(), names);

      // The open sheet follows the decks of the app, which hold both kinds.
      await harness.topics.refresh();
      await pumpHubFrames(tester);
      expect(listed(), names);

      for (final path in ['/facet-counts', '/lessons/generate']) {
        expect(api.filtersTo(path), isNotEmpty, reason: path);
        expect(api.filtersTo(path).map((f) => f['card_kinds']).toSet(), {kind.apiValue}, reason: path);
      }
      await close(tester);
    });
  }

  testWidgets('only Words follows the free vocab pack', (tester) async {
    bool asked() => api.requests.any((r) => r.url.path.endsWith('/lessons/pack-status'));
    await open(tester, CardKind.sentences);
    expect(asked(), isFalse);
    await close(tester);

    await open(tester, CardKind.words);
    expect(asked(), isTrue);
    await close(tester);
  });

  testWidgets('a new language starts on A1.1 in Words', (tester) async {
    await open(tester, CardKind.words);
    expect(lessonDecks(), {1});
    await close(tester);
  });

  testWidgets('a new language starts on every sentences deck in Phrases, and on no words deck', (tester) async {
    await open(tester, CardKind.sentences);
    expect(lessonDecks(), {3, 4});
    await close(tester);
  });

  testWidgets('a filter saved on sentences decks only turns every words deck on in Words', (tester) async {
    SharedPreferences.setMockInitialValues({'learn_filter_sheet_v2_7_it': _savedFilter([3])});
    await open(tester, CardKind.words);
    expect(lessonDecks(), {1, 2});
    await close(tester);
  });

  testWidgets('Phrases has its own saved filter', (tester) async {
    SharedPreferences.setMockInitialValues({
      'learn_filter_sheet_v2_7_it': _savedFilter([2]),
      'learn_filter_sheet_v2_7_it_sentences': _savedFilter([4]),
    });
    await open(tester, CardKind.sentences);
    expect(lessonDecks(), {4});
    await close(tester);
  });

  testWidgets('the first sentences deck is on in Phrases as soon as it is there', (tester) async {
    final decks = [..._wordDecks];
    final harness = await open(tester, CardKind.sentences, decks: decks);
    expect(lessonDecks(), isEmpty);

    decks.add(_deck(4, 'My sentences', CardKind.sentences));
    await harness.topics.refresh();
    await pumpHubFrames(tester);
    expect(lessonDecks(), {4});
    // Every deck and the cards without one: no deck filter ("" would be only the latter).
    expect(api.filtersTo('/leitner-distribution').last['topic_ids'], isNull);
    await close(tester);
  });

  testWidgets("a first deck of one's own is on in Phrases next to a public one not followed", (tester) async {
    final decks = [
      ..._wordDecks,
      Topic(id: 9, name: 'Public', createdByUserId: 99, visibility: 'public', wordType: 'sentences'),
    ];
    final harness = await open(tester, CardKind.sentences, decks: decks);
    expect(lessonDecks(), {9});

    decks.add(_deck(4, 'My sentences', CardKind.sentences));
    await harness.topics.refresh();
    await pumpHubFrames(tester);
    expect(lessonDecks(), {4, 9});
    await close(tester);
  });

  testWidgets('the Words and Phrases hubs can be mounted together', (tester) async {
    LessonOutboxStore.debugReset();
    final harness = CardsScreenHarness(user: _user, decks: _decks);
    addTearDown(harness.dispose);
    harness.splashHold.setInitialPageReady(true);
    await harness.pump(
      tester,
      home: const IndexedStack(
        children: [
          LearnTabScreen(kind: CardKind.words),
          LearnTabScreen(kind: CardKind.sentences, isCurrentTab: false, forceInitialLoad: true),
        ],
      ),
    );
    await pumpHubFrames(tester);

    expect(tester.takeException(), isNull);
    for (final kind in CardKind.values) {
      final hub = find.byWidgetPredicate(
        (widget) => widget is LearnTabScreen && widget.kind == kind,
        skipOffstage: false,
      );
      expect(
        find.descendant(
          of: hub,
          matching: find.byKey(LearnHubTourKeys.startLearning(kind), skipOffstage: false),
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: kind.name,
      );
    }
    await close(tester);
  });

  testWidgets('a lesson asked for one card carries the kind of the card', (tester) async {
    addTearDown(SingleConceptLessonNotifier().clear);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    SingleConceptLessonNotifier().request(5, kind: CardKind.sentences, context: context);

    final request = SingleConceptLessonNotifier().requested;
    expect((request?.conceptId, request?.kind), (5, CardKind.sentences));
  });
}
