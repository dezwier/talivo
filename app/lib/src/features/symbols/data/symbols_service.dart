import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/kept_board_helper.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';

/// The symbols of a language's script: whether it has any, and the decks with the learner's state.
/// Answers go out with the lesson (`POST /lessons/complete`), not from here.
class SymbolsService {
  const SymbolsService({CourseTransport transport = const ApiClientCourseTransport()}) : _transport = transport;

  final CourseTransport _transport;

  static String _code(String language) => language.trim().toLowerCase();

  /// `GET /symbols/status`: whether [learningLanguage] has symbols to learn; the app's Symbols
  /// mode shows only then. An older API without the route (404) counts as none.
  Future<bool> hasSymbols({required String learningLanguage}) async {
    try {
      final data = await _transport.get(
        '/symbols/status',
        queryParameters: {'learning_language': _code(learningLanguage)},
      );
      return data is Map && data['has_symbols'] == true;
    } on NotFoundException {
      return false;
    }
  }

  /// `GET /symbols`: the decks of [learningLanguage] with the learner's bins; example words come
  /// with their meaning in [nativeLanguage]. Kept on the device, [keptBoard] reads it.
  Future<ApiAnswer<SymbolBoard>> board({
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.ask(
        _boardName(nativeLanguage, learningLanguage),
        () => _transport.get(
          '/symbols',
          queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
        ),
        SymbolBoard.fromJson,
      );

  static String _boardName(String native, String learning) => 'symbols_board_${_code(native)}_${_code(learning)}';

  /// Holds back the board kept for [userId] and the pair ([holdBackKept]).
  static Future<void> holdBackKeptBoard(int userId, String native, String learning) =>
      holdBackKept(_boardName(native, learning), userId);

  /// The board [userId] last got for the pair, from the device; null when there is none it can
  /// read. No request.
  Future<SymbolBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.getParsed(_boardName(nativeLanguage, learningLanguage), userId, SymbolBoard.fromJson);

  /// A lesson just done goes into the kept board of [userId] and the pair: its symbols are [learned]
  /// or [reviewed] before the API says so ([writeLessonIntoKeptBoard]). No request.
  Future<void> patchKeptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    Set<String> learned = const {},
    Set<String> reviewed = const {},
  }) =>
      writeLessonIntoKeptBoard(
        _boardName(nativeLanguage, learningLanguage),
        userId: userId,
        cardsOf: (board) => jsonMaps(board['decks'])
            .expand((deck) => jsonMaps(deck['groups']))
            .expand((group) => jsonMaps(group['symbols'])),
        idKey: 'key',
        learned: learned,
        reviewed: reviewed,
      );

  /// `POST /symbols/audio`: the URL of the clip that says the symbol [key] (made on first ask).
  Future<String> audioUrl({required String learningLanguage, required String key}) async {
    final data = await _transport.post('/symbols/audio', body: {
      'learning_language': _code(learningLanguage),
      'key': key,
    });
    final url = data is Map ? data['url'] : null;
    if (url is! String || url.isEmpty) throw const FormatException('symbol audio without a url');
    return url;
  }
}

/// The app's symbols check for its mode switch (`StudyModeProvider`): [SymbolsService.hasSymbols].
Future<bool> Function(String learning) symbolsAvailabilityCheck([
  SymbolsService service = const SymbolsService(),
]) =>
    (learning) => service.hasSymbols(learningLanguage: learning);
