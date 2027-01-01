import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/data/words_first_open_store.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen_body.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_image_action_overlay.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_empty_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_error_view.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import '../../support/account_server.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/fake_connectivity.dart';
import '../../support/mock_api.dart';

/// Card [id]: "word<id>" in English, "parola<id>" in Italian, in deck 2.
Map<String, dynamic> _card(int id) => {
      'concept_id': id,
      'user_id': 7,
      'kind': 'words',
      'lemmas': [
        for (final (language, text) in [('en', 'word$id'), ('it', 'parola$id')])
          {'id': id * 10 + language.length, 'concept_id': id, 'language_code': language, 'translation': text},
      ],
      'topics': [
        {'id': 2, 'name': 'Other words'},
      ],
    };

const _filterKey = 'cards_filter_sheet_v1_7_it';

/// A filter on deck 1, where none of the kept cards are.
final _savedFilter = jsonEncode({
  'v': 2,
  'topic_mode': 'subset',
  'topic_ids': [1],
  'include_without_topic': false,
});

/// The images on the device: none.
class _NoImages extends Fake implements BaseCacheManager {
  @override
  Future<void> removeFile(String key) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();
  final l10n = lookupAppLocalizations(const Locale('en'));
  late FakeConnectivity connectivity;

  setUp(() {
    WordsFirstOpenStore.debugNewRun();
    // Opened before: the sort is random.
    SharedPreferences.setMockInitialValues({_filterKey: _savedFilter, 'words_opened_7_it': true});
    api.reset();
    api.dictionaryItems = [_card(500), _card(501)];
    connectivity = FakeConnectivity();
  });

  /// Keeps [cards] as the whole Words list, fetched now. Written at once: an isolate, which
  /// [CardsListStore.write] uses for so many, does not answer in a widget test.
  Future<void> keepCards(Iterable<int> cards, {String learning = 'it'}) async {
    await ApiResponseCache.instance.set(CardsListStore.nameOf(CardKind.words, 'en', learning), 7, {
      'items': [for (final id in cards) _card(id)],
    });
  }

  Future<void> keep(int count) => keepCards([for (var id = 1; id <= count; id++) id]);

  void goOffline() {
    api.offline = true;
    connectivity.online = false;
  }

  void goOnline() {
    api.offline = false;
    connectivity.online = true;
  }

  Future<CardsScreenHarness> open(WidgetTester tester, {int? kept, bool isCurrentTab = true, double height = 1400}) async {
    if (kept != null) await keep(kept);
    final harness = CardsScreenHarness(
      user: createTestUser,
      decks: [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'Other words', CardKind.words)],
      connectivity: connectivity,
    );
    addTearDown(harness.dispose);
    await harness.pump(tester, size: Size(400, height), locale: const Locale('en'), isCurrentTab: isCurrentTab);
    // Past the retries of the requests that fail.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    return harness;
  }

  DictionaryController controllerOf(WidgetTester tester) =>
      tester.widget<DictionaryScreenBody>(find.byType(DictionaryScreenBody)).controller;

  /// The requests for the list on screen, not those for the list kept on the device.
  List<Map<String, dynamic>> listRequests() =>
      [for (final body in api.bodiesTo('/dictionary')) if (body['page_size'] != 100) body];

  Finder count(int cards) => find.text(l10n.cardsMyCardsCount(cards));

  Future<DictionaryItemWidget> openFirstCard(WidgetTester tester) async {
    await tester.tap(find.byType(WordCardTile).first);
    await pumpHubFrames(tester);
    return tester.widget<DictionaryItemWidget>(find.byType(DictionaryItemWidget).first);
  }

  testWidgets('offline cold start shows the whole kept list and the Offline note', (tester) async {
    goOffline();
    await open(tester, kept: 130);

    expect(listRequests().last['sort_by'], 'random');
    expect((listRequests().last['filter_config'] as Map)['topic_ids'], '1');
    expect(find.text(l10n.offlineNote), findsOneWidget);
    expect(count(130), findsOneWidget);
    expect(find.byType(WordCardTile), findsWidgets);
    expect(find.byType(DictionaryErrorView), findsNothing);
    final controller = controllerOf(tester);
    expect(controller.showsKeptList, isTrue);
    expect(controller.hasNextPage, isFalse);
    // The filter and the sort are as they were.
    expect(controller.selectedTopicIds, {1});
    expect(controller.sortOption, SortOption.random);
    expect((await SharedPreferences.getInstance()).getString(_filterKey), _savedFilter);
    await closeApp(tester);
  });

  testWidgets('offline, scrolling to the end and pulling to refresh make no request', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();

    await tester.widget<AppRefreshIndicator>(find.byType(AppRefreshIndicator)).onRefresh();
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -9000), 9000);
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(find.text('parola130'), findsWidgets);
    expect(find.byType(CommunityDecksCardSection), findsNothing);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('search offline finds a card on the device and makes no request', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();

    await tester.tap(find.byTooltip('Filter'));
    await pumpHubFrames(tester);
    for (final query in ['WORD77', 'parola77']) {
      await tester.enterText(find.descendant(of: find.byType(FilterSheet), matching: find.byType(TextField)), query);
      await pumpHubFrames(tester);
      expect(controllerOf(tester).filteredItems.map((item) => item.conceptId), [77], reason: query);
      expect(count(1), findsOneWidget);
    }
    await tester.enterText(find.descendant(of: find.byType(FilterSheet), matching: find.byType(TextField)), 'nothing');
    await pumpHubFrames(tester);
    expect(controllerOf(tester).filteredItems, isEmpty);
    expect(count(0), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(FilterSheet), matching: find.byType(TextField)), '');
    await pumpHubFrames(tester);
    expect(count(130), findsOneWidget);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('offline, the filter sheet opens at once; Apply and the sort are off', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();

    await tester.tap(find.byTooltip('Filter'));
    await tester.pump();
    expect(find.byType(FilterSheet), findsOneWidget);
    await pumpHubFrames(tester);
    expect(find.text(l10n.needsConnection), findsOneWidget);
    await tester.tap(find.text(l10n.dictionarySortOldest), warnIfMissed: false);
    await tester.tap(find.text('Other words'), warnIfMissed: false);
    await tester.tap(find.byIcon(Icons.close).last);
    await pumpHubFrames(tester);

    expect(find.byType(FilterSheet), findsNothing);
    expect(controllerOf(tester).sortOption, SortOption.random);
    expect(controllerOf(tester).selectedTopicIds, {1});
    expect((await SharedPreferences.getInstance()).getString(_filterKey), _savedFilter);
    expect(count(130), findsOneWidget);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a sort chosen before the connection dropped is not applied when the sheet closes', (tester) async {
    await open(tester, kept: 130);
    await tester.tap(find.byTooltip('Filter'));
    await pumpHubFrames(tester);
    await tester.tap(find.text(l10n.dictionarySortOldest));
    await tester.pump();
    goOffline();
    await tester.pump();
    api.requests.clear();
    await tester.tap(find.byIcon(Icons.close).last);
    await pumpHubFrames(tester);
    expect(controllerOf(tester).sortOption, SortOption.random);
    expect(listRequests(), isEmpty);
    await closeApp(tester);
  });

  testWidgets('offline, edit, delete, create, learn this card, report and the image actions are not shown',
      (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();

    final fab = find.byType(DictionaryFabButtons);
    expect(find.descendant(of: fab, matching: find.byIcon(Icons.add)), findsNothing);
    expect(find.byTooltip('Filter'), findsOneWidget);

    final card = await openFirstCard(tester);
    await tester.longPress(find.byType(DictionaryItemWidget).first, warnIfMissed: false);
    await pumpHubFrames(tester);
    expect(find.byType(DictionaryItemImageActionOverlay), findsNothing);
    expect(card.onDelete, isNull);
    expect(card.onTopicTap, isNull, reason: 'a deck has its own edit and follow controls');
    for (final image in tester.widgetList<ConceptImageWidget>(find.byType(ConceptImageWidget))) {
      expect(image.showEditButtons, isFalse);
    }
    expect(api.requests.where((request) => request.method != 'GET'), isEmpty);
    await closeApp(tester);
  });

  testWidgets('online, the same controls are there', (tester) async {
    await open(tester);
    expect(find.descendant(of: find.byType(DictionaryFabButtons), matching: find.byIcon(Icons.add)), findsOneWidget);
    expect(find.byType(CommunityDecksCardSection), findsOneWidget);
    expect(find.text(l10n.offlineNote), findsNothing);
    final card = await openFirstCard(tester);
    await tester.longPress(find.byType(DictionaryItemWidget).first, warnIfMissed: false);
    await pumpHubFrames(tester);
    expect(find.byType(DictionaryItemImageActionOverlay), findsOneWidget);
    expect(card.onDelete, isNotNull);
    expect(card.onTopicTap, isNotNull);
    await closeApp(tester);
  });

  testWidgets('a card with its actions shown: they go when the connection drops, also one that waited',
      (tester) async {
    await open(tester);
    final create = tester.widget<DictionaryFabButtons>(find.byType(DictionaryFabButtons)).onCreatePressed!;
    await openFirstCard(tester);
    await tester.longPress(find.byType(DictionaryItemWidget).first, warnIfMissed: false);
    await pumpHubFrames(tester);
    final actions = find.byType(DictionaryItemImageActionOverlay);
    expect(actions, findsOneWidget);
    final lesson = SingleConceptLessonNotifier();
    final lessonBefore = lesson.requested;
    final answer = api.hanging = Completer<void>();
    api.requests.clear();
    unawaited(tester.widget<DictionaryItemImageActionOverlay>(actions).onLearn(tester.element(actions)));
    await tester.pump();
    expect(api.requests, hasLength(1), reason: 'it asks whether the card can be learned');

    goOffline();
    await tester.pump();
    expect(actions, findsNothing);
    final card = tester.widget<DictionaryItemWidget>(find.byType(DictionaryItemWidget).first);
    expect(card.showLongPressActions, isFalse);
    expect(card.onDelete, isNull);
    expect(card.onTopicTap, isNull);
    answer.complete();
    api.requests.clear();
    create(); // as tapped before that frame
    await pumpHubFrames(tester);
    expect(find.byType(GenerateFlashcardsScreen), findsNothing);
    expect(lesson.requested, lessonBefore);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a delete confirmed after the connection dropped starts nothing', (tester) async {
    await open(tester);
    (await openFirstCard(tester)).onDelete!();
    await pumpHubFrames(tester);
    goOffline();
    api.requests.clear();
    await tester.tap(find.descendant(of: find.byType(DeleteDictionaryDialog), matching: find.byType(FilledButton)));
    await pumpHubFrames(tester);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('offline, the image actions start nothing', (tester) async {
    final harness = CardsScreenHarness(user: createTestUser, connectivity: connectivity);
    addTearDown(harness.dispose);
    await harness.pump(
      tester,
      home: Scaffold(
        body: ConceptImageWidget(
          item: PairedDictionaryItem.fromJson({..._card(4), 'concept_term': 'house'}),
          size: 200,
          showEditButtons: true,
        ),
      ),
    );
    goOffline();
    api.requests.clear();
    await tester.tap(find.byIcon(Icons.auto_awesome));
    await tester.tap(find.byIcon(Icons.photo_library));
    await pumpHubFrames(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(api.requests.where((request) => request.method != 'GET'), isEmpty);
    await closeApp(tester);
  });

  testWidgets('offline with nothing kept, the error view says there is no connection', (tester) async {
    goOffline();
    await open(tester);
    expect(find.byType(DictionaryErrorView), findsOneWidget);
    expect(find.text(l10n.offlinePlaceholderTitle), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('offline, a kept list without cards offers nothing to add', (tester) async {
    goOffline();
    await open(tester, kept: 0);
    expect(find.byType(DictionaryEmptyView), findsOneWidget);
    expect(find.byType(CommunityDecksCardSection), findsNothing);
    expect(find.text(l10n.cardsOrAddFromCommunityDecks), findsNothing);
    expect(find.text('Create new cards or remove your filters'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('when the connection comes back the list loads from the API', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();

    goOnline();
    connectivity.online = true; // told twice
    await pumpHubFrames(tester);
    expect(listRequests(), hasLength(1));
    expect(listRequests().single['page'], 1);
    expect((listRequests().single['filter_config'] as Map)['topic_ids'], '1', reason: 'the saved filter applies again');
    expect(controllerOf(tester).showsKeptList, isFalse);
    expect(count(2), findsOneWidget);
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(find.descendant(of: find.byType(DictionaryFabButtons), matching: find.byIcon(Icons.add)), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the connection is back while another tab shows: the list loads once it is shown', (tester) async {
    goOffline();
    final harness = await open(tester, kept: 130);
    Future<void> show(bool isCurrentTab) => harness.pump(tester,
        size: const Size(400, 1400), locale: const Locale('en'), isCurrentTab: isCurrentTab);
    await show(false);
    api.requests.clear();
    goOnline();
    await pumpHubFrames(tester);
    expect(listRequests(), isEmpty);

    await show(true);
    await show(false);
    await show(true);
    expect(listRequests(), hasLength(1));
    expect(controllerOf(tester).showsKeptList, isFalse);
    await closeApp(tester);
  });

  testWidgets('a tab first shown after the connection came back loads once', (tester) async {
    goOffline();
    final harness = await open(tester, kept: 130, isCurrentTab: false);
    goOnline();
    await pumpHubFrames(tester);
    api.requests.clear();
    await harness.pump(tester, size: const Size(400, 1400), locale: const Locale('en'), isCurrentTab: true);
    await pumpHubFrames(tester);
    expect(listRequests(), hasLength(1));
    await closeApp(tester);
  });

  testWidgets('the connection is back while a card is open: the list loads once it is closed', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    await tester.tap(find.text('parola20').first);
    await pumpHubFrames(tester);
    api.requests.clear();
    goOnline();
    await pumpHubFrames(tester);
    expect(find.byType(CardStackView), findsOneWidget);
    expect(listRequests(), isEmpty);

    await tester.tap(find.byKey(const ValueKey<String>(CardStackView.closeKey)));
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(find.byType(CardStackView), findsNothing);
    expect(listRequests(), hasLength(1));
    expect(count(2), findsOneWidget);
    await closeApp(tester);
  });

  /// The tab after a switch to Spanish made without a connection, which is back; the switch is not sent.
  Future<CardsScreenHarness> openSwitched(WidgetTester tester) async {
    api.account = AccountServer.userJson(7);
    goOffline();
    final harness = await open(tester, kept: 130);
    await harness.auth.updateUserLanguages(null, 'es');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    goOnline();
    await pumpHubFrames(tester);
    expect(harness.auth.languageChangeWaiting, isTrue);
    expect(controllerOf(tester).showsKeptList, isFalse);
    expect(api.bodiesTo('/dictionary').where((body) => body['page_size'] == 100), isEmpty);
    api.requests.clear();
    return harness;
  }

  testWidgets('once the language change is sent the list loads once, and the whole list is kept', (tester) async {
    final harness = await openSwitched(tester);
    unawaited(harness.auth.sendLanguageChange());
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(harness.auth.languageChangeWaiting, isFalse);
    expect(listRequests().map((body) => body['page']), [1]);
    expect(api.bodiesTo('/dictionary').where((body) => body['page_size'] == 100), hasLength(1));
    expect(await CardsListStore.read(userId: 7, kind: CardKind.words, native: 'en', learning: 'es'), hasLength(2));

    api.requests.clear();
    unawaited(harness.auth.sendLanguageChange()); // nothing waits
    await pumpHubFrames(tester);
    expect(api.requests, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a language change sent while another tab shows, or under an open card: the list loads after that',
      (tester) async {
    final harness = await openSwitched(tester);
    Future<void> show(bool isCurrentTab) => harness.pump(tester,
        size: const Size(400, 1400), locale: const Locale('en'), isCurrentTab: isCurrentTab);
    await openFirstCard(tester);
    api.requests.clear();
    unawaited(harness.auth.sendLanguageChange());
    await pumpHubFrames(tester);
    expect(listRequests(), isEmpty);
    await show(false);
    expect(listRequests(), isEmpty);
    await show(true);
    expect(listRequests(), hasLength(1));
    await closeApp(tester);
  });

  /// Opens the tab online over a list of 125 cards, of which two pages load.
  Future<void> openPaged(WidgetTester tester, {required bool kept}) async {
    api
      ..pagesDictionary = true
      ..dictionaryItems = [for (var id = 125; id > 0; id--) _card(id)];
    await open(tester, kept: kept ? 130 : null, height: 400);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await pumpHubFrames(tester);
    // The list kept from page 1 on is not what the test is about.
    if (!kept) await ApiResponseCache.instance.remove(CardsListStore.nameOf(CardKind.words, 'en', 'it'), 7);
    expect(controllerOf(tester).pairedItems, hasLength(60));
    expect(controllerOf(tester).hasNextPage, isTrue);
    expect(controllerOf(tester).totalItems, 125);
    api.requests.clear();
  }

  List<int> shown(WidgetTester tester) => [for (final item in controllerOf(tester).pairedItems) item.conceptId];

  Future<void> scrollToEnd(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
      await pumpHubFrames(tester);
    }
  }

  testWidgets('the connection drops in the middle of the list: the kept cards follow those on screen', (tester) async {
    await openPaged(tester, kept: true);
    final before = shown(tester);
    goOffline();
    await scrollToEnd(tester);

    expect(shown(tester).take(60), before, reason: 'the learner stays where they are');
    expect(shown(tester).toSet(), {for (var id = 1; id <= 130; id++) id});
    expect(shown(tester), hasLength(130));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(controllerOf(tester).showsKeptList, isTrue);
    expect(controllerOf(tester).totalItems, 130);
    expect(listRequests(), hasLength(1), reason: 'the one that failed');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 20000));
    await pumpHubFrames(tester);
    expect(count(130), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('connected again but the server not reached yet: the list stays in its order', (tester) async {
    await openPaged(tester, kept: true);
    goOffline();
    await scrollToEnd(tester);
    final before = shown(tester);
    api.requests.clear();
    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(listRequests(), hasLength(1));
    expect(controllerOf(tester).showsKeptList, isTrue);
    expect(controllerOf(tester).isLoading, isFalse);
    expect(shown(tester), before);
    await closeApp(tester);
  });

  testWidgets('the connection drops in the middle of the list with nothing kept: no endless spinner', (tester) async {
    await openPaged(tester, kept: false);
    final before = shown(tester);
    goOffline();
    await scrollToEnd(tester);
    expect(shown(tester), before);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(DictionaryErrorView), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the connection drops: the title counts the cards on screen', (tester) async {
    await openPaged(tester, kept: true);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 20000));
    await pumpHubFrames(tester);
    final listed = shown(tester).length;
    expect(listed, lessThan(125));
    expect(count(125), findsOneWidget);
    connectivity.online = false;
    await pumpHubFrames(tester);
    expect(count(listed), findsOneWidget);
    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(count(125), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a short drop leaves a list from the API as it is', (tester) async {
    await openPaged(tester, kept: true);
    final before = shown(tester);
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    connectivity.online = false;
    await pumpHubFrames(tester);
    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(api.requests, isEmpty);
    expect(shown(tester), before);
    expect(position.pixels, offset);
    await closeApp(tester);
  });

  testWidgets('connected again after a next page failed with nothing kept, scrolling asks for it again', (tester) async {
    await openPaged(tester, kept: false);
    final before = shown(tester);
    goOffline();
    await scrollToEnd(tester);
    expect(listRequests(), isNotEmpty);
    expect(controllerOf(tester).showsKeptList, isFalse);
    api.requests.clear();
    goOnline();
    await pumpHubFrames(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2050))); // it asks no sooner
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 100));
    await pumpHubFrames(tester);
    expect(listRequests().first['page'], 2);
    expect(shown(tester).take(60), before);
    expect(shown(tester), hasLength(greaterThan(60)));
    await closeApp(tester);
  });

  testWidgets('the server answers with an error once connected again: the kept list stays', (tester) async {
    goOffline();
    await open(tester, kept: 130);
    api.requests.clear();
    goOnline();
    api.dictionaryStatus = 502;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(listRequests(), isNotEmpty);
    expect(find.byType(DictionaryErrorView), findsNothing);
    expect(controllerOf(tester).showsKeptList, isTrue);
    expect(controllerOf(tester).isLoading, isFalse);
    expect(count(130), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('online, a list request that cannot reach the server shows the kept list', (tester) async {
    api.offline = true;
    await open(tester, kept: 130);
    expect(count(130), findsOneWidget);
    expect(find.text(l10n.offlineNote), findsNothing);
    expect(find.descendant(of: find.byType(DictionaryFabButtons), matching: find.byIcon(Icons.add)), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('online with a working connection the tab makes the same requests as before', (tester) async {
    await open(tester, kept: 130); // fresh: not fetched again
    expect(listRequests(), hasLength(1));
    expect(api.bodiesTo('/dictionary'), hasLength(1));
    await openFirstCard(tester);
    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(listRequests(), hasLength(1));
    expect(controllerOf(tester).showsKeptList, isFalse);
    await closeApp(tester);
  });

  group('the controller', () {
    late AuthProvider auth;
    late DictionaryController controller;
    late bool isOnline;

    setUp(() {
      auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
      isOnline = true;
      controller = DictionaryController(auth, kind: CardKind.words, isOnline: () => isOnline)..enableListFetches();
    });
    tearDown(() {
      controller.dispose();
      auth.dispose();
    });

    test('a list of 2,000 cards is shown whole', () async {
      await keep(2000);
      api.offline = true;
      await controller.refresh();
      expect(controller.showsKeptList, isTrue);
      expect(controller.totalItems, 2000);
      expect(controller.pairedItems.first.kind, CardKind.words);
      expect(controller.pairedItems.last.cards.last.translation, 'parola2000');
      expect(controller.errorMessage, isNull);
      expect(controller.isRefreshing, isFalse);
    });

    test('offline, a filter, a sort or a changed card does nothing while the kept list shows', () async {
      await keep(3);
      api.offline = true;
      isOnline = false;
      await controller.refresh();
      api.requests.clear();

      final sort = controller.sortOption;
      controller.setSortOption(SortOption.timeCreatedOldFirst);
      controller.batchUpdateFilters(topicIds: {2});
      controller.reloadFirstPage();
      await controller.refresh();
      await controller.loadMoreDictionary();
      await CardsListStore.markDue(7);
      await controller.keepWholeList();
      await pumpEventQueue();
      expect(api.requests, isEmpty);
      expect(controller.sortOption, sort);
      expect(controller.totalItems, 3);

      api.offline = false;
      isOnline = true;
      await controller.reloadAfterReconnect();
      expect(controller.showsKeptList, isFalse);
      expect(api.listFilters.single['topic_ids'], '2');
      await pumpEventQueue();
    });

    test('online, a search, a sort and a filter change are asked of the API, and the kept list comes back', () async {
      await keep(12);
      api.offline = true;
      await controller.refresh();

      api.requests.clear();
      controller.setSearchQuery('parola1');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await pumpEventQueue();
      expect(api.listFilters.single['search'], 'parola1');
      expect(controller.showsKeptList, isTrue);
      expect(controller.pairedItems.map((item) => item.conceptId), [1, 10, 11, 12]);

      api.requests.clear();
      controller.setSearchQuery('');
      await pumpEventQueue();
      expect(api.bodiesTo('/dictionary'), hasLength(1));
      expect(controller.totalItems, 12);

      api.requests.clear();
      controller.setSortOption(SortOption.timeCreatedOldFirst);
      await pumpEventQueue();
      expect(api.bodiesTo('/dictionary').single['sort_by'], 'recent_asc');
      expect(controller.showsKeptList, isTrue);
      expect(controller.totalItems, 12);
      expect(controller.sortOption, SortOption.timeCreatedOldFirst);

      api.requests.clear();
      controller.batchUpdateFilters(topicIds: {2});
      await pumpEventQueue();
      expect(api.listFilters.single['topic_ids'], '2');
      expect(controller.showsKeptList, isTrue);
      expect(controller.totalItems, 12);
      expect(controller.selectedTopicIds, {2});

      api.offline = false;
      await controller.refresh();
      expect(controller.showsKeptList, isFalse);
      expect(api.bodiesTo('/dictionary').last['sort_by'], 'recent_asc');
      expect(api.listFilters.last['topic_ids'], '2');
      await pumpEventQueue();
    });

    test('a search in the kept list shows at once what is found there, and then what the API finds', () async {
      await keep(12);
      api.offline = true;
      await controller.refresh();
      expect(controller.showsKeptList, isTrue);
      final answer = Completer<void>();
      api
        ..offline = false
        ..hanging = answer
        ..requests.clear();

      controller.setSearchQuery('parola1');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(api.listFilters, hasLength(1), reason: 'the phone says it is online: the API is asked');
      expect(controller.pairedItems.map((item) => item.conceptId), [1, 10, 11, 12]);
      expect(controller.totalItems, 4);

      answer.complete();
      await pumpEventQueue();
      expect(controller.pairedItems.map((item) => item.conceptId), [500, 501]);
      expect(controller.showsKeptList, isFalse);
    });

    test('online, a next page that cannot reach the server is asked again after a while, without kept cards', () async {
      await keep(130);
      api
        ..pagesDictionary = true
        ..dictionaryItems = [for (var id = 125; id > 0; id--) _card(id)];
      await controller.refresh();
      await controller.loadMoreDictionary();
      expect(controller.pairedItems, hasLength(60));

      api
        ..offline = true
        ..requests.clear();
      await controller.loadMoreDictionary();
      await controller.loadMoreDictionary(); // too soon
      expect(api.bodiesTo('/dictionary'), hasLength(1));
      expect(controller.pairedItems, hasLength(60));
      expect(controller.showsKeptList, isFalse);
      expect(controller.hasNextPage, isTrue);
      expect(controller.totalItems, 125);

      api.offline = false;
      await Future<void>.delayed(const Duration(milliseconds: 2050));
      await controller.loadMoreDictionary();
      expect(api.bodiesTo('/dictionary').map((body) => body['page']), [2, 2]);
      expect(controller.pairedItems, hasLength(120));
    });

    test('a filter changed while the list loads again is asked for', () async {
      await keep(3);
      api.offline = true;
      await controller.refresh();
      api
        ..offline = false
        ..requests.clear();
      final reload = controller.reloadAfterReconnect();
      controller.batchUpdateFilters(topicIds: {2});
      await reload;
      await pumpEventQueue();
      expect(api.listFilters.last['topic_ids'], '2');
      expect(controller.showsKeptList, isFalse);
    });

    test('a search that cannot reach the server is done in the kept list', () async {
      await keep(12);
      await controller.refresh();
      api.offline = true;
      controller.setSearchQuery('parola1');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await pumpEventQueue();
      expect(controller.pairedItems.map((item) => item.conceptId), [1, 10, 11, 12]);
      expect(controller.totalItems, 4);
    });

    test('a language switch shows the kept list of the new pair, not the cached first page', () async {
      await keepCards([70, 71, 72], learning: 'fr');
      await keep(3);
      api.offline = true;
      await controller.refresh();
      auth.debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'fr',
        createdAt: '2026-01-01T00:00:00Z',
      ));
      expect(controller.showsKeptList, isFalse);
      await controller.loadForLanguageSwitch();
      await pumpEventQueue();
      expect(controller.pairedItems.map((item) => item.conceptId), [70, 71, 72]);
    });

    test('the pair changes while the kept list is read: the cards of the old pair are not shown', () async {
      await keep(2000); // read and parsed off the UI thread: there is time in between
      api.offline = true;
      final load = controller.refresh();
      while (api.bodiesTo('/dictionary').isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      auth.debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'fr',
        createdAt: '2026-01-01T00:00:00Z',
      ));
      await load;
      expect(controller.showsKeptList, isFalse);
      expect(controller.pairedItems, isEmpty);
    });

    test('a cached first page gives way to the kept list', () async {
      WordsFirstOpenStore.debugNewRun();
      SharedPreferences.setMockInitialValues({}); // pack order, which has a cached page
      controller.initialize();
      await pumpEventQueue();
      expect(controller.totalItems, 2);
      await keep(5);
      final later = DictionaryController(auth, kind: CardKind.words)..enableListFetches();
      addTearDown(later.dispose);
      api.offline = true;
      later.initialize();
      await pumpEventQueue();
      expect(later.showsKeptList, isTrue);
      expect(later.totalItems, 5);
      expect(later.isShowingCachedPage, isFalse);
    });

    test('an answer that cannot be read is not a missing connection', () async {
      await keep(3);
      api.dictionaryItems = [
        {'concept_id': 'not a number'},
      ];
      await controller.refresh();
      expect(controller.showsKeptList, isFalse);
      expect(controller.errorMessage, isNotNull);
    });

    test('a deleted card does not come back with the next search', () async {
      await keep(12);
      api.offline = true;
      await controller.refresh();
      api.offline = false;
      ConceptImageCache.debugUseDiskCache(_NoImages());
      addTearDown(() => ConceptImageCache.debugUseDiskCache(null));
      expect(await controller.deleteItem(controller.pairedItems.first), isNull);
      expect(controller.pairedItems, hasLength(11));
      controller.setSearchQuery('parola');
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await pumpEventQueue();
      expect(controller.pairedItems.map((item) => item.conceptId), [500, 501], reason: 'the API is asked again');
    });
  });
}
