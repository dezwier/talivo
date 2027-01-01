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
    if (error != null) throw error!;
    return reply;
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
