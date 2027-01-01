import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _symbol(String key, {bool inDeck = false, int bin = 0, bool due = false}) =>
    {'key': key, 'symbol': key, 'romanization': key, 'in_deck': inDeck, 'leitner_bin': bin, 'due': due};

/// Two decks; the second has two groups.
class _Api implements CourseTransport {
  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async => {
        'learning_language': 'jp',
        'decks': [
          {
            'key': 'hiragana',
            'groups': [
              {'key': 'vowels', 'symbols': [_symbol('h.a'), _symbol('h.i')]},
            ],
          },
          {
            'key': 'katakana',
            'groups': [
              {'key': 'vowels', 'symbols': [_symbol('k.a', inDeck: true, bin: 3, due: true)]},
              {'key': 'k', 'symbols': [_symbol('k.ka'), _symbol('k.ki', inDeck: true, bin: 2, due: true)]},
            ],
          },
        ],
      };

  @override
  Future<dynamic> post(String path, {Object? body}) => throw UnimplementedError();

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final service = SymbolsService(transport: _Api());

  Future<void> patch({int userId = 7}) => service.patchKeptBoard(
      userId: userId, nativeLanguage: 'en', learningLanguage: 'JP', learned: {'h.a', 'k.ka'}, reviewed: {'k.a'});

  Future<List<(String, bool, int, bool)>?> kept() async {
    final board = await service.keptBoard(userId: 7, nativeLanguage: 'en', learningLanguage: 'jp');
    return board == null
        ? null
        : [for (final card in board.symbols) (card.key, card.inDeck, card.leitnerBin, card.due)];
  }

  test('a learned symbol is in the deck and not due; a reviewed one is no longer due; the rest is as it was', () async {
    await (await service.board(nativeLanguage: 'en', learningLanguage: 'jp')).keep(7);
    await patch(userId: 8); // has none: nothing
    await patch();
    expect(await kept(), [
      ('h.a', true, 1, false),
      ('h.i', false, 0, false),
      ('k.a', true, 3, false),
      ('k.ka', true, 1, false),
      ('k.ki', true, 2, true),
    ]);
  });

  test('without a kept board, or with one that cannot be read, a patch does nothing and does not throw', () async {
    await patch();
    expect(await kept(), isNull);
    for (final broken in ['x', '[1]', '{"decks": 3}', '{"decks": [1, {"groups": [null, {"symbols": [2]}]}]}']) {
      await ApiResponseCache.instance.set('symbols_board_en_jp', 7, broken);
      await patch();
    }
  });
}
