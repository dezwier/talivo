import 'dart:async';
import 'dart:convert';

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

  /// The kind `GET /concepts/{id}` answers with.
  var conceptKind = 'words';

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
    } else if (path.endsWith('/concepts/count/total')) {
      body = {'count': serverIds.length};
    } else if (path.contains('/lemmas/concept/')) {
      final id = int.parse(path.split('/').last);
      body = [_lemma(id, 'en'), _lemma(id, 'fr')];
    } else if (path.contains('/concepts/')) {
      body = {'id': int.parse(path.split('/').last), 'user_id': 7, 'kind': conceptKind, 'term': 'new'};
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
    conceptKind = 'words';
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    controller = DictionaryController(auth, kind: CardKind.words)..enableListFetches();
  });

  tearDown(() {
    controller.dispose();
    auth.dispose();
  });

  Future<List<int>?> kept({CardKind kind = CardKind.words, int userId = 7, String learning = 'fr'}) async {
    final items = await CardsListStore.read(userId: userId, kind: kind, native: 'en', learning: learning);
    return items?.map((item) => item['concept_id'] as int).toList();
  }

  Future<void> keep(List<int> ids, {required Duration age, CardKind kind = CardKind.words}) => CardsListStore.write(
        userId: 7,
        kind: kind,
        native: 'en',
        learning: 'fr',
        items: [for (final id in ids) _item(id, kind.apiValue)],
        now: DateTime.now().subtract(age),
      );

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

  test('a user change during the last page writes nothing of the first user', () async {
    onWholePage = (page) {
      if (page == 3) auth.debugSetCurrentUserForTest(_user(id: 8));
    };
    await controller.keepWholeList();
    expect(await kept(), isNull);
    expect(await kept(userId: 8), isNull);

    await pumpEventQueue(times: 200); // the list of the new user loads, and then their whole list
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

  test('a card deleted during the fetch does not come back: nothing is written', () async {
    onWholePage = (page) async {
      if (page == 3) await ApiResponseCache.instance.removeConceptFromDictionary(7, 230);
    };
    await controller.keepWholeList();
    expect(await kept(), isNull);
  });

  test('without a user nothing is fetched', () async {
    auth.debugSetCurrentUserForTest(null);
    await controller.keepWholeList();
    expect(wholePages, isEmpty);
  });

  test('opening the tab keeps the whole list, without changing what it shows', () async {
    controller.initialize();
    await pumpEventQueue(times: 200);
    expect(await kept(), serverIds);
    expect(controller.pairedItems, hasLength(20));

    await controller.refresh();
    await pumpEventQueue(times: 200);
    expect(wholePages, hasLength(3), reason: 'once a day');
  });

  test('a language switch keeps the whole list of the new pair', () async {
    auth.debugSetCurrentUserForTest(_user(learning: 'es'));
    await controller.loadForLanguageSwitch();
    await pumpEventQueue(times: 200);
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

  test('a card moved to Phrases is in the kept Phrases list only', () async {
    await keep([1, 2], age: Duration.zero);
    await keep([3], age: Duration.zero, kind: CardKind.sentences);
    conceptKind = 'sentences';

    expect(await controller.refreshConceptItem(2), isFalse);

    expect(await kept(), [1]);
    expect(await kept(kind: CardKind.sentences), [2, 3]);
  });

  test('a card edited is changed in the kept list of the pair it was asked for', () async {
    await keep([1, 2], age: Duration.zero);
    await CardsListStore.write(
        userId: 7, kind: CardKind.words, native: 'en', learning: 'es', items: [_item(1), _item(2)]);

    expect(await controller.refreshConceptItem(2), isTrue);

    Future<Object?> term(String learning) async => (await CardsListStore.read(
            userId: 7, kind: CardKind.words, native: 'en', learning: learning))!
        .last['concept_term'];
    expect(await term('fr'), 'new');
    expect(await term('es'), isNull);
  });
}
