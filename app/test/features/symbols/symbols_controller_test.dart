import 'dart:async';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbols_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learn/lesson_pack_fakes.dart' show pendingLesson;

/// `GET /symbols` with [learned] of the two hiragana in the deck, and one katakana.
Map<String, dynamic> _boardJson({int learned = 0}) => {
      'learning_language': 'jp',
      'decks': [
        {
          'key': 'hiragana',
          'name': 'Hiragana',
          'groups': [
            {
              'key': 'vowels',
              'kind': 'basic',
              'symbols': [
                for (final (i, symbol) in ['あ', 'い'].indexed)
                  {'key': 'hiragana.$i', 'symbol': symbol, 'romanization': '$i', 'in_deck': i < learned},
              ],
            },
          ],
        },
        {
          'key': 'katakana',
          'name': 'Katakana',
          'groups': [
            {
              'key': 'vowels',
              'kind': 'basic',
              'symbols': [
                {'key': 'katakana.0', 'symbol': 'ア', 'romanization': 'a', 'in_deck': false},
              ],
            },
          ],
        },
      ],
    };

class _Api implements CourseTransport {
  Object? reply = _boardJson();

  /// While set, an answer waits for it.
  Completer<void>? held;

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    final answer = reply;
    await held?.future;
    return answer ?? (throw Exception('offline'));
  }

  @override
  Future<dynamic> post(String path, {Object? body}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

void main() {
  late _Api api;
  late SymbolsService service;
  setUp(() {
    api = _Api();
    service = SymbolsService(transport: api);
  });

  SymbolsController controller() {
    final controller = SymbolsController(service: service, mayFetch: (_) async => true);
    addTearDown(controller.dispose);
    return controller;
  }

  Future<void> enJp(SymbolsController c) => c.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'JP');

  test('the deck filter survives a refresh, not another pair', () async {
    final c = controller();
    await enJp(c);
    expect(c.isFiltered, isFalse);
    c.selectDecks({'katakana'});
    await c.refresh();
    expect(c.deckKeys, {'katakana'});
    expect(c.isFiltered, isTrue);

    await c.setPair(userId: 7, nativeLanguage: 'fr', learningLanguage: 'jp');
    expect(c.deckKeys, {'hiragana', 'katakana'});
  });

  test('the counts follow the picked decks', () async {
    api.reply = _boardJson(learned: 1);
    final c = controller();
    await enJp(c);
    expect(c.counts.freshCount, 2);
    c.selectDecks({'katakana'});
    expect(c.counts.freshCount, 1);
    expect(c.deck?.key, 'katakana');
  });

  test('without a connection the board kept for this user and pair shows', () async {
    api.reply = _boardJson(learned: 1);
    await enJp(controller());
    api.reply = null;

    final c = controller();
    await enJp(c);
    expect(c.failed, isFalse);
    expect(c.boardIsFresh, isFalse);
    expect(c.board!.symbols.where((card) => card.inDeck), hasLength(1));

    await c.setPair(userId: 8, nativeLanguage: 'en', learningLanguage: 'jp');
    expect(c.board, isNull);
    expect(c.failed, isTrue);
  });

  test('showKept during a request: its answer leaves the file as it was', () async {
    final c = controller();
    await enJp(c);
    final held = api.held = Completer<void>();
    final refreshing = c.refresh();
    await pumpEventQueue();
    // A lesson is written into the kept board meanwhile.
    await ApiResponseCache.instance.set('symbols_board_en_jp', 7, _boardJson(learned: 2));
    await c.showKept();
    held.complete();
    await refreshing;
    expect(c.board!.symbols.where((card) => card.inDeck), hasLength(2));
    final kept = await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp');
    expect(kept!.symbols.where((card) => card.inDeck), hasLength(2));
  });

  group('the hub and the Cards screen, each with its own controller', () {
    int learned(SymbolBoard? board) => board!.symbols.where((card) => card.inDeck).length;
    Future<SymbolBoard?> kept() => service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp');
    Future<void> patch() => service
        .patchKeptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp', learned: {'hiragana.0', 'hiragana.1'});

    test('a request one has running when the other writes a lesson down does not undo it', () async {
      final cards = controller();
      await enJp(cards);
      final held = api.held = Completer<void>();
      final refreshing = cards.refresh();
      await pumpEventQueue();
      await patch();
      held.complete();
      await refreshing;
      expect(learned(cards.board), 2);
      expect(cards.boardIsFresh, isFalse);
      expect(learned(await kept()), 2);

      // The API took the lesson: what it says now is what shows and is kept.
      api
        ..held = null
        ..reply = _boardJson(learned: 1);
      await cards.refresh();
      expect(learned(cards.board), 1);
      expect(cards.boardIsFresh, isTrue);
      expect(learned(await kept()), 1);
    });

    test("back on the one without a connection, the other's lesson shows", () async {
      final cards = controller();
      await enJp(cards);
      await patch();
      api.reply = null;
      await cards.resume(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp');
      expect(learned(cards.board), 2);
      expect(cards.boardIsFresh, isFalse);
    });
  });

  test('an answer after the sign-out is not written', () async {
    final held = api.held = Completer<void>();
    final c = controller();
    final setting = enJp(c);
    await pumpEventQueue();
    c.forgetUnless(null);
    held.complete();
    await setting;
    expect(await ApiResponseCache.instance.get('symbols_board_en_jp', 7), isNull);
  });

  test('a waiting lesson the board sends before it loads is told, once', () async {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    final send = LessonService.send;
    addTearDown(() => LessonService.send = send);
    LessonService.send = (_) async {};
    final completions = LessonCompletionNotifier();
    addTearDown(completions.dispose);
    var told = 0;
    completions.addListener(() => told++);
    await LessonOutboxStore.put(pendingLesson(userId: 7));

    final c = SymbolsController(service: service); // the app's own gate
    addTearDown(c.dispose);
    await enJp(c);
    expect(c.boardIsFresh, isTrue);
    expect(told, 1);
  });

  test('a kept board that is not one counts as none', () async {
    for (final broken in ['x', '[1]', '{"learning_language": "jp", "de']) {
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, broken);
      expect(await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp'), isNull);
    }
  });
}
