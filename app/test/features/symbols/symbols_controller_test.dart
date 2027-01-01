import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbols_controller.dart';
import 'package:flutter_test/flutter_test.dart';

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

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async =>
      reply ?? (throw Exception('offline'));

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

  test('a kept board that is not one counts as none', () async {
    for (final broken in ['x', '[1]', '{"learning_language": "jp", "de']) {
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, broken);
      expect(await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp'), isNull);
    }
  });
}
