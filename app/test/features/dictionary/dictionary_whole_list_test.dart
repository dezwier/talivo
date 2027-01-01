import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/kept_cards_list.dart';

User _user({int id = 7, String learning = 'fr'}) => User(
      id: id,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

Map<String, dynamic> _item(int id, [String kind = 'words']) =>
    {'concept_id': id, 'user_id': 7, 'kind': kind, 'lemmas': <Object>[]};

Map<String, dynamic> _lemma(int conceptId, String language) =>
    {'id': conceptId * 10, 'concept_id': conceptId, 'language_code': language, 'translation': 'text'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The ids of the cards the server has, in pack order.
  var serverIds = <int>[];

  /// The bodies of the whole-list requests: those for 100 cards.
  final wholePages = <Map<String, dynamic>>[];

  /// Runs before a whole-list page is answered.
  FutureOr<void> Function(int page)? onWholePage;

  /// A change of the languages cannot be sent.
  var changeFails = false;

  Future<http.Response> answer(http.Request request) async {
    final path = request.url.path;
    Object? body;
    if (path.endsWith('/dictionary')) {
      final asked = jsonDecode(request.body) as Map<String, dynamic>;
      final page = asked['page'] as int;
      final size = asked['page_size'] as int;
      if (size == 100) {
        wholePages.add(asked);
        await onWholePage?.call(page);
      }
      final rest = serverIds.skip((page - 1) * size);
      body = {
        'items': [for (final id in rest.take(size)) _item(id)],
        'total': serverIds.length,
        'page': page,
        'page_size': size,
        'has_next': rest.length > size,
        'has_previous': page > 1,
      };
    } else if (path.endsWith('/auth/update-languages')) {
      if (changeFails) throw http.ClientException('offline');
      body = {'user': _user(learning: 'es').toJson(), 'message': 'ok'};
    } else if (path.endsWith('/concepts/count/total')) {
      body = {'count': serverIds.length};
    } else if (path.contains('/lemmas/concept/')) {
      final id = int.parse(path.split('/').last);
      body = [_lemma(id, 'en'), _lemma(id, 'fr')];
    } else if (path.contains('/concepts/')) {
      body = {'id': int.parse(path.split('/').last), 'user_id': 7, 'kind': 'words', 'term': 'new'};
    }
    return http.Response(jsonEncode(body ?? {'detail': 'not mocked'}), body == null ? 404 : 200,
        headers: {'content-type': 'application/json'});
  }

  http.runWithClient(ApiClient.new, () => MockClient(answer));

  late AuthProvider auth;
  late DictionaryController controller;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    serverIds = [for (var id = 230; id > 0; id--) id];
    wholePages.clear();
    onWholePage = null;
    changeFails = false;
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    controller = DictionaryController(auth, kind: CardKind.words)..enableListFetches();
  });

  /// Waits for [condition]: a large list is written by another isolate.
  Future<void> until(FutureOr<bool> Function() condition) async {
    final patience = Stopwatch()..start();
    while (!await condition()) {
      if (patience.elapsed > const Duration(seconds: 10)) fail('it never came');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<bool> due({String learning = 'fr'}) =>
      CardsListStore.isDue(userId: 7, kind: CardKind.words, native: 'en', learning: learning);

  tearDown(() {
    controller.dispose();
    auth.dispose();
  });

  Future<List<int>?> kept({CardKind kind = CardKind.words, int userId = 7, String learning = 'fr'}) async {
    final items = await CardsListStore.read(userId: userId, kind: kind, native: 'en', learning: learning);
    return items?.map((item) => item.conceptId).toList();
  }

  Future<void> keep(List<int> ids, {required Duration age}) async {
    await CardsListStore.write(
      userId: 7,
      kind: CardKind.words,
      native: 'en',
      learning: 'fr',
      items: [for (final id in ids) _item(id)],
    );
    ageKeptCards(age);
  }

  test('the whole list is fetched in pages of 100 and kept', () async {
    await controller.keepWholeList();

    expect(wholePages.map((page) => page['page']), [1, 2, 3]);
    for (final page in wholePages) {
      expect(page['sort_by'], 'pack');
      expect(page['filter_config'],
          {'user_id': 7, 'visible_languages': 'en,fr', 'include_without_topic': true, 'card_kinds': 'words'});
    }
    expect(await kept(), serverIds);
  });

  test('a list kept less than a day ago is not fetched again', () async {
    await keep([1], age: const Duration(hours: 23));
    await controller.keepWholeList();
    expect(wholePages, isEmpty);
    expect(await kept(), [1]);
  });

  test('a list kept more than a day ago is fetched again', () async {
    await keep([1], age: const Duration(hours: 25));
    await controller.keepWholeList();
    expect(wholePages, hasLength(3));
    expect(await kept(), serverIds);
  });

  test('a page that fails keeps the file as it was', () async {
    await keep([1], age: const Duration(days: 2));
    onWholePage = (page) => page == 2 ? throw http.ClientException('offline') : null;
    await controller.keepWholeList();
    expect(wholePages.map((page) => page['page']), isNot(contains(3)));
    expect(await kept(), [1]);

    expect(await due(), isTrue);
    onWholePage = null;
    await controller.keepWholeList();
    expect(await kept(), serverIds, reason: 'the next list load tries again');
  });

  test('a pair change during the fetch writes nothing', () async {
    onWholePage = (page) {
      if (page == 2) auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    };
    await controller.keepWholeList();
    expect(wholePages, hasLength(2));
    expect(await kept(), isNull);
    expect(await kept(learning: 'es'), isNull);
  });

  test('no whole list is kept while a change of languages waits; it is fetched once that is sent', () async {
    changeFails = true;
    await auth.updateUserLanguages(null, 'es');
    expect(auth.languageChangeWaiting, isTrue);
    await controller.refresh();
    await controller.keepWholeList();
    await pumpEventQueue();
    expect(controller.pairedItems, hasLength(20));
    expect(wholePages, isEmpty, reason: 'the API would choose the cards for the language before');
    expect(await kept(learning: 'es'), isNull);

    changeFails = false;
    await auth.sendLanguageChange();
    await controller.refresh();
    await until(() async => await kept(learning: 'es') != null);
    expect(await kept(learning: 'es'), serverIds);
  });

  test('a card whose words come from the API later makes the kept lists due', () async {
    await keep([1], age: const Duration(seconds: 5));
    expect(await due(), isFalse);
    expect(await controller.refreshConceptItem(1), isTrue);
    expect(await due(), isTrue);
  });

  test('a user change during the last page writes nothing of the first user', () async {
    onWholePage = (page) {
      if (page == 3) auth.debugSetCurrentUserForTest(_user(id: 8));
    };
    await controller.keepWholeList();
    expect(await kept(), isNull);
    expect(await kept(userId: 8), isNull);

    // The list of the new user loads, and then their whole list.
    await until(() async => await kept(userId: 8) != null);
    expect(wholePages.map((page) => (page['filter_config'] as Map)['user_id']), [7, 7, 7, 8, 8, 8]);
    expect(await kept(), isNull);
    expect(await kept(userId: 8), serverIds);
  });

  test('the list of a new pair does not wait for the fetch of the one before', () async {
    final firstPage = Completer<void>();
    onWholePage = (_) => wholePages.length == 1 ? firstPage.future : null;
    final before = controller.keepWholeList();
    await pumpEventQueue();
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await controller.keepWholeList();
    expect(await kept(learning: 'es'), serverIds);
    firstPage.complete();
    await before;
    expect(await kept(), isNull);
  });

  test('a second call while one runs makes no request', () async {
    await Future.wait([controller.keepWholeList(), controller.keepWholeList()]);
    expect(wholePages, hasLength(3));
  });

  test('back at the first pair during its fetch: that fetch ends, one new one runs', () async {
    final firstPage = Completer<void>();
    onWholePage = (_) => wholePages.length == 1 ? firstPage.future : null;
    final before = controller.keepWholeList();
    await pumpEventQueue();
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    auth.debugSetCurrentUserForTest(_user());
    final again = controller.keepWholeList();
    await pumpEventQueue();
    firstPage.complete();
    await Future.wait([before, again, controller.keepWholeList()]);
    // The first page of the fetch that no longer counts, and the three of the one that does.
    expect(wholePages.map((page) => page['page']), [1, 1, 2, 3]);
    expect(await kept(), serverIds);
  });

  for (final page in [1, 3]) {
    test('a card that changes while page $page is fetched: nothing is written and the list stays due', () async {
      await keep([1], age: const Duration(days: 2));
      onWholePage = (asked) async {
        if (asked == page) await CardsListStore.markDue(7);
      };
      await controller.keepWholeList();
      expect(wholePages, hasLength(page));
      expect(await kept(), [1]);
      expect(await due(), isTrue);
    });
  }

  test('a card that changes while the file is written: the list stays due', () async {
    await keep([1], age: const Duration(days: 2));
    final run = controller.keepWholeList();
    await until(() => wholePages.length == 3);
    await pumpEventQueue(times: 3);
    await CardsListStore.markDue(7);
    await run;
    expect(await due(), isTrue);
  });

  test('without a user nothing is fetched', () async {
    auth.debugSetCurrentUserForTest(null);
    await controller.keepWholeList();
    expect(wholePages, isEmpty);
  });

  test('opening the tab keeps the whole list, without changing what it shows', () async {
    controller.initialize();
    await until(() async => !await due());
    expect(await kept(), serverIds);
    expect(controller.pairedItems, hasLength(20));

    await controller.refresh();
    await pumpEventQueue();
    expect(wholePages, hasLength(3), reason: 'once a day');

    await CardsListStore.markDue(7);
    await nextSecond();
    await controller.refresh();
    await until(() async => !await due());
    expect(wholePages, hasLength(6), reason: 'a card changed');
  });

  test('a language switch keeps the whole list of the new pair', () async {
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await controller.loadForLanguageSwitch();
    await until(() async => !await due(learning: 'es'));
    expect(await kept(learning: 'es'), serverIds);
  });

  test('a list load is done before the whole list is', () async {
    final hanging = Completer<void>();
    onWholePage = (_) => hanging.future;
    await controller.refresh();
    expect(controller.isRefreshing, isFalse);
    expect(controller.pairedItems, hasLength(20));
    hanging.complete();
  });

  test('the kept list is neither read nor patched while online', () async {
    // No list: reading it says so.
    final name = CardsListStore.nameOf(CardKind.words, 'en', 'fr');
    await keep([1, 2], age: Duration.zero);
    await ApiResponseCache.instance.set(name, 7, 'unreadable');
    final said = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => said.add(message ?? '');
    addTearDown(() => debugPrint = print);

    controller.initialize();
    await until(() => controller.pairedItems.isNotEmpty);
    await controller.refreshConceptItem(2);
    await ApiResponseCache.instance.removeConceptFromDictionary(7, 2);
    await CardsListStore.markDue(7);
    await nextSecond();
    await controller.refresh();
    await until(() async => !await due()); // fetched again after the change
    await controller.refresh();
    await pumpEventQueue();

    expect(said.where((line) => line.contains(name)), isEmpty);
    await ApiResponseCache.instance.set(name, 7, 'unreadable');
    await kept();
    expect(said.where((line) => line.contains(name)), isNotEmpty, reason: 'a read would have been noticed');
  });

  group('after the last change', () {
    setUp(() {
      controller.dispose();
      controller =
          DictionaryController(auth, kind: CardKind.words, wholeListDelay: const Duration(milliseconds: 60));
    });

    test('the list is fetched again once, without a list load', () async {
      await keep([1], age: Duration.zero);
      for (var change = 0; change < 4; change++) {
        await CardsListStore.markDue(7);
        await Future<void>.delayed(const Duration(milliseconds: 15));
        expect(wholePages, isEmpty);
      }
      await until(() async => wholePages.length == 3 && (await kept())!.length > 1);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(wholePages, hasLength(3));
      expect(await kept(), serverIds);
    });

    test('nothing is fetched once the tab is gone', () async {
      await CardsListStore.markDue(7);
      controller.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(wholePages, isEmpty);
      controller = DictionaryController(auth, kind: CardKind.words); // for the tearDown
    });
  });
}
