import 'dart:async';
import 'dart:convert';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTransport implements CourseTransport {
  String? method;
  String? path;
  Map<String, String>? query;
  Object? body;
  Object? reply;
  Object? error;

  /// The bodies posted; [onPost], when set, answers them.
  final posted = <Map<String, dynamic>>[];
  Object? Function(Map<String, dynamic> body)? onPost;

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) async {
    method = 'DELETE';
    this.path = path;
    query = queryParameters;
    if (error != null) throw error!;
    return reply;
  }

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    method = 'GET';
    this.path = path;
    query = queryParameters;
    if (error != null) throw error!;
    return reply;
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    method = 'POST';
    this.path = path;
    this.body = body;
    posted.add(body! as Map<String, dynamic>);
    if (error != null) throw error!;
    return onPost == null ? reply : onPost!(posted.last);
  }
}

/// [inner], each `POST` after what [wait] gives.
class _SlowTransport extends _FakeTransport {
  _SlowTransport(this.inner, this.wait);

  final _FakeTransport inner;
  final Future<void> Function() wait;

  @override
  Future<dynamic> post(String path, {Object? body}) async {
    await wait();
    return inner.post(path, body: body);
  }
}

Map<String, dynamic> _cardJson(int id) => {
      'id': id,
      'name': 'n',
      'content': {'title': 'T', 'rule': 'R'},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeTransport transport;
  late CourseService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    transport = _FakeTransport();
    service = CourseService(transport: transport);
  });

  test('board asks /course with both languages, lowercased', () async {
    transport.reply = {'native_language': 'en', 'learning_language': 'es', 'generation': null, 'steps': []};
    final board = (await service.board(nativeLanguage: ' EN', learningLanguage: 'es')).value;
    expect(transport.method, 'GET');
    expect(transport.path, '/course');
    expect(transport.query, {'native_language': 'en', 'learning_language': 'es'});
    expect(board.learningLanguage, 'es');
  });

  group('the kept board', () {
    setUp(() => transport.reply = {
          'native_language': 'en',
          'learning_language': 'es',
          'generation': 1,
          'steps': [
            {'id': 3, 'name': 'n', 'category': 'syntax', 'cefr': 'A1', 'title': 'T', 'has_card': true, 'in_deck': true},
          ],
        });

    test("is the API's answer, for the same user and pair alone", () async {
      final answer = await service.board(nativeLanguage: ' EN', learningLanguage: 'es');
      await answer.keep(7);
      transport.path = null;
      final kept = await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'ES ');
      expect([for (final step in kept!.steps) (step.id, step.title, step.inDeck)], [(3, 'T', true)]);
      expect(kept.hasGeneration, answer.value.hasGeneration);
      expect(await ApiResponseCache.instance.get('course_board_en_es', 7), isNotNull);

      expect(await service.keptBoard(userId: 8, nativeLanguage: 'en', learningLanguage: 'es'), isNull);
      expect(await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'it'), isNull);
      expect(transport.path, isNull, reason: 'no request');
    });

    test('is not written until the answer is kept', () async {
      await service.board(nativeLanguage: 'en', learningLanguage: 'es');
      expect(await ApiResponseCache.instance.get('course_board_en_es', 7), isNull);
    });

    test('that is not a board counts as none', () async {
      for (final broken in ['x', '[1]', '{"steps": [{"id": 3']) {
        await ApiResponseCache.instance.set('course_board_en_es', 7, broken);
        expect(await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'es'), isNull);
      }
    });
  });

  group('a lesson written into the kept board', () {
    Map<String, dynamic> step(int id, {bool inDeck = false, int bin = 0, bool due = false}) => {
          'id': id,
          'name': 'n$id',
          'category': 'syntax',
          'cefr': 'A1',
          'title': 'T$id',
          'has_card': true,
          'in_deck': inDeck,
          'leitner_bin': bin,
          'due': due,
        };

    setUp(() => transport.reply = {
          'native_language': 'en',
          'learning_language': 'fr',
          'generation': 1,
          'leitner_max_bins': 7,
          'steps': [step(1), step(2, inDeck: true, bin: 3, due: true), step(3), step(4, inDeck: true, bin: 2, due: true)],
        });

    Future<ApiAnswer<CourseBoard>> ask() => service.board(nativeLanguage: 'en', learningLanguage: 'fr');
    Future<void> patch({int userId = 7, Set<int> learned = const {1}, Set<int> reviewed = const {2}}) =>
        service.patchKeptBoard(
            userId: userId, nativeLanguage: ' EN', learningLanguage: 'fr', learned: learned, reviewed: reviewed);
    Future<List<(int, bool, int, bool)>?> kept({int userId = 7}) async {
      final board = await service.keptBoard(userId: userId, nativeLanguage: 'en', learningLanguage: 'fr');
      return board == null
          ? null
          : [for (final step in board.steps) (step.id, step.inDeck, step.leitnerBin, step.due)];
    }

    const patched = [(1, true, 1, false), (2, true, 3, false), (3, false, 0, false), (4, true, 2, true)];
    const asAnswered = [(1, false, 0, false), (2, true, 3, true), (3, false, 0, false), (4, true, 2, true)];

    test('a learned card is in the deck and not due; a reviewed one is no longer due; the rest is as it was', () async {
      await (await ask()).keep(7);
      await patch();
      expect(await kept(), patched);
      final raw = jsonDecode((await ApiResponseCache.instance.get('course_board_en_fr', 7))!) as Map;
      expect(raw['leitner_max_bins'], 7, reason: 'what the app does not read stays too');
      expect((raw['steps'] as List).first['title'], 'T1');
    });

    test('is for that user alone', () async {
      await (await ask()).keep(7);
      await (await ask()).keep(8);
      await patch(userId: 8);
      expect(await kept(), asAnswered);
      expect(await kept(userId: 8), patched);
    });

    test('without a kept board, or with one that cannot be read, it does nothing and does not throw', () async {
      await patch();
      expect(await kept(), isNull);
      for (final broken in ['x', '[1]', '{"steps": 3}', '{"steps": [{"id": 3', '{"steps": [null, 4]}']) {
        await ApiResponseCache.instance.set('course_board_en_fr', 7, broken);
        await patch();
      }
    });

    test('an answer asked for before it is outdated and is not kept; one asked for after it is', () async {
      await (await ask()).keep(7);
      final early = await ask();
      expect(early.outdated(7), isFalse);
      await patch();
      expect(early.outdated(7), isTrue);
      expect(early.outdated(8), isFalse, reason: 'another user');
      await early.keep(7);
      expect(await kept(), patched);

      final late = await ask();
      expect(late.outdated(7), isFalse);
      await late.keep(7);
      expect(await kept(), asAnswered);
    });

    test('with nothing kept to write it into, an answer on its way is still good', () async {
      final early = await ask();
      await patch();
      expect(early.outdated(7), isFalse);
      await early.keep(7);
      expect(await kept(), asAnswered);
    });
  });

  test('card asks /course/cards/{id}', () async {
    transport.reply = _cardJson(7);
    final card = await service.card(7);
    expect(transport.path, '/course/cards/7');
    expect(card!.id, 7);
  });

  test('card is null on a 404 and rethrows other errors', () async {
    transport.error = NotFoundException('nope');
    expect(await service.card(7), isNull);
    transport.error = ServerException('boom', 500);
    await expectLater(service.card(7), throwsA(isA<ServerException>()));
  });

  test('review posts the filters and parses the cards', () async {
    transport.reply = [_cardJson(1), _cardJson(2)];
    final cards = await service.review(
      nativeLanguage: 'en',
      learningLanguage: 'es',
      cardIds: [1, 2],
      topic: 'verbs',
      cefr: 'A1',
      dueOnly: true,
      maxN: 5,
    );
    expect(transport.method, 'POST');
    expect(transport.path, '/course/review');
    expect(transport.body, {
      'native_language': 'en',
      'learning_language': 'es',
      'card_ids': [1, 2],
      'topic': 'verbs',
      'cefr': 'A1',
      'due_only': true,
      'max_n': 5,
    });
    expect(cards.map((c) => c.id), [1, 2]);
  });

  test('review leaves out the filters that are not set', () async {
    transport.reply = <dynamic>[];
    await service.review(nativeLanguage: 'en', learningLanguage: 'es');
    expect(transport.body, {'native_language': 'en', 'learning_language': 'es'});
  });

  group('keepCards', () {
    late bool mayFetch;
    late List<int> gateAsked;
    setUp(() {
      mayFetch = true;
      gateAsked = [];
      transport.onPost = (body) => [for (final id in body['card_ids'] as List<int>) _cardJson(id)];
      service = CourseService(
        transport: transport,
        mayFetch: (userId) async {
          gateAsked.add(userId);
          return mayFetch;
        },
      );
    });

    List<int> range(int from, int to) => [for (var i = from; i <= to; i++) i];
    Future<void> keep(List<int> ids, {bool again = false, bool Function()? wanted}) => service.keepCards(
        userId: 7, nativeLanguage: 'EN', learningLanguage: 'fr', ids: ids, again: again, wanted: wanted);
    Future<Set<int>> kept({int userId = 7}) async =>
        (await service.keptCards(userId: userId, nativeLanguage: 'en', learningLanguage: 'fr')).keys.toSet();
    List<List<int>> asked() => [for (final body in transport.posted) body['card_ids'] as List<int>];
    Future<void> age(Duration age) async {
      final raw = await ApiResponseCache.instance.get('course_cards_en_fr', 7);
      await ApiResponseCache.instance.set('course_cards_en_fr', 7, {
        ...jsonDecode(raw!) as Map<String, dynamic>,
        'written_at': DateTime.now().subtract(age).toIso8601String(),
      });
    }

    test('asks 30 ids a request and only the ids not kept', () async {
      await keep(range(1, 70));
      expect(asked().map((ids) => ids.length), [30, 30, 10]);
      expect(transport.posted.first,
          {'native_language': 'en', 'learning_language': 'fr', 'card_ids': range(1, 30), 'max_n': 30});
      expect(transport.posted.last['max_n'], 10);
      expect(await kept(), range(1, 70).toSet());
      expect(await kept(userId: 8), isEmpty);
      transport.posted.clear();
      await keep(range(1, 72));
      expect(asked(), [
        [71, 72]
      ]);
      transport.posted.clear();
      await keep(range(1, 72));
      expect(asked(), isEmpty);
    });

    test('one request after another', () async {
      final first = Completer<void>();
      var answered = 0;
      final slow = _SlowTransport(transport, () => answered++ == 0 ? first.future : Future.value());
      service = CourseService(transport: slow, mayFetch: (_) async => true);
      final keeping = keep(range(1, 40));
      await pumpEventQueue();
      expect(asked(), isEmpty);
      expect(answered, 1);
      first.complete();
      await keeping;
      expect(asked(), hasLength(2));
    });

    test('the cards no longer asked for are dropped', () async {
      await keep([1, 2, 3]);
      await keep([2, 3, 4]);
      expect(await kept(), {2, 3, 4});
      transport.posted.clear();
      await keep([2, 3]);
      expect(await kept(), {2, 3});
      expect(asked(), isEmpty);
    });

    test('a failed request keeps what came before it, asks no further, and drops nothing', () async {
      await keep([500]);
      transport.posted.clear();
      transport.onPost = (body) {
        final ids = body['card_ids'] as List<int>;
        if (ids.contains(31)) throw NetworkException('offline');
        return [for (final id in ids) _cardJson(id)];
      };
      await keep(range(1, 90));
      expect(asked(), hasLength(2));
      expect(await kept(), {...range(1, 30), 500});
    });

    test('nothing is asked while a lesson waits to be sent', () async {
      mayFetch = false;
      await keep([1, 2]);
      await keep([1, 2], again: true);
      expect(asked(), isEmpty);
      expect(gateAsked, [7, 7]);
    });

    test('a lesson put in the outbox between two requests: no more are asked, nothing is dropped or counted as new',
        () async {
      await keep([...range(1, 40), 500]);
      await age(const Duration(hours: 25));
      transport.posted.clear();
      gateAsked.clear();
      final answer = transport.onPost!;
      transport.onPost = (body) {
        mayFetch = false;
        return answer(body);
      };
      await keep(range(1, 40));
      expect(asked(), [range(1, 30)]);
      expect(gateAsked, [7, 7]);
      expect(await kept(), {...range(1, 40), 500});

      mayFetch = true;
      transport.posted.clear();
      transport.onPost = answer;
      await keep(range(1, 40));
      expect(asked().map((ids) => ids.length), [30, 10], reason: 'still over a day old');
    });

    test('again: the ids are asked though they are kept; the other cards stay', () async {
      await keep([1, 2, 3]);
      transport.posted.clear();
      await keep([2], again: true);
      expect(asked(), [
        [2]
      ]);
      expect(await kept(), {1, 2, 3});
    });

    test('kept for over a day: all are asked, once; a card added since does not put that off', () async {
      await keep([1, 2]);
      await age(const Duration(hours: 23));
      transport.posted.clear();
      await keep([1, 2]);
      expect(asked(), isEmpty);

      await age(const Duration(hours: 25));
      await keep([2], again: true);
      transport.posted.clear();
      await keep([1, 2]);
      await keep([1, 2]);
      expect(asked(), [
        [1, 2]
      ]);
    });

    test('kept for over a day and cut short: all are asked the next time', () async {
      await keep(range(1, 40));
      await age(const Duration(hours: 25));
      transport.posted.clear();
      final answer = transport.onPost!;
      transport.onPost = (body) => transport.posted.length == 2 ? throw NetworkException('offline') : answer(body);
      await keep(range(1, 40));
      transport.posted.clear();
      transport.onPost = answer;
      await keep(range(1, 40));
      expect(asked().map((ids) => ids.length), [30, 10]);
    });

    test('no longer wanted (another user or pair): the answer on its way is not kept, nothing more is asked', () async {
      var wanted = true;
      final answer = transport.onPost!;
      transport.onPost = (body) {
        wanted = false;
        return answer(body);
      };
      await keep(range(1, 40), wanted: () => wanted);
      expect(asked(), hasLength(1));
      expect(await kept(), isEmpty);
    });

    test('no ids: no request (the API would answer with any card)', () async {
      await keep([]);
      await keep([], again: true);
      expect(asked(), isEmpty);
    });

    test('an answer that is no list of cards does not throw', () async {
      for (final odd in [null, 'x', [1, null], {'detail': 'no'}]) {
        transport.onPost = (_) => odd;
        await keep([1]);
      }
      expect(await kept(), isEmpty);
    });
  });

  test('forgetKept removes the kept board and cards of the user and pair, and no others', () async {
    final cache = ApiResponseCache.instance;
    for (final (user, pair) in [(7, 'en_it'), (7, 'en_fr'), (8, 'en_it')]) {
      await cache.set('course_board_$pair', user, {'steps': <Object>[]});
      await cache.set('course_cards_$pair', user, {
        'written_at': DateTime.now().toIso8601String(),
        'cards': {'1': _cardJson(1)},
      });
    }
    await service.forgetKept(userId: 7, nativeLanguage: ' EN', learningLanguage: 'it');
    for (final (user, learning, kept) in [(7, 'it', false), (7, 'fr', true), (8, 'it', true)]) {
      expect(await service.keptBoard(userId: user, nativeLanguage: 'en', learningLanguage: learning),
          kept ? isNotNull : isNull);
      expect(await service.keptCards(userId: user, nativeLanguage: 'en', learningLanguage: learning),
          kept ? isNotEmpty : isEmpty);
    }
  });

  test('resetProgress deletes /course/progress for the pair', () async {
    await service.resetProgress(nativeLanguage: ' EN', learningLanguage: 'it');
    expect(transport.method, 'DELETE');
    expect(transport.path, '/course/progress');
    expect(transport.query, {'native_language': 'en', 'learning_language': 'it'});
  });

  test('resetProgress with startNew asks for the new course', () async {
    await service.resetProgress(nativeLanguage: 'en', learningLanguage: 'it', startNew: true);
    expect(transport.query, {'native_language': 'en', 'learning_language': 'it', 'start_new': 'true'});
  });

  test('newGeneration reads GET /course/status; null from an older API', () async {
    transport.reply = {'has_course': true, 'new_generation': 2};
    expect(await service.newGeneration(nativeLanguage: 'EN', learningLanguage: 'it'), 2);
    expect(transport.path, '/course/status');
    transport.reply = {'has_course': true};
    expect(await service.newGeneration(nativeLanguage: 'en', learningLanguage: 'it'), isNull);
    transport.error = NotFoundException('no');
    expect(await service.newGeneration(nativeLanguage: 'en', learningLanguage: 'it'), isNull);
  });

  test('hasCourse reads GET /course/status (never the board, which pins)', () async {
    transport.reply = {'has_course': true};
    expect(await service.hasCourse(nativeLanguage: 'EN', learningLanguage: ' It '), isTrue);
    expect(transport.method, 'GET');
    expect(transport.path, '/course/status');
    expect(transport.query, {'native_language': 'en', 'learning_language': 'it'});

    transport.reply = {'has_course': false};
    expect(await service.hasCourse(nativeLanguage: 'en', learningLanguage: 'it'), isFalse);
  });

  test('hasCourse: an older API without the route (404) has no course; other errors throw', () async {
    transport.error = NotFoundException('Not Found');
    expect(await service.hasCourse(nativeLanguage: 'en', learningLanguage: 'it'), isFalse);
    transport.error = Exception('offline');
    expect(service.hasCourse(nativeLanguage: 'en', learningLanguage: 'it'), throwsException);
  });
}
