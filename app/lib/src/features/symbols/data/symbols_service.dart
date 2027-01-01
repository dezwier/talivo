import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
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
  /// with their meaning in [nativeLanguage]. With [userId] it is kept on the device ([keptBoard]).
  Future<SymbolBoard> board({
    required String nativeLanguage,
    required String learningLanguage,
    int? userId,
  }) async {
    final data = await _transport.get(
      '/symbols',
      queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
    );
    final json = Map<String, dynamic>.from(data as Map);
    final board = SymbolBoard.fromJson(json);
    if (userId != null) {
      await ApiResponseCache.instance.set(_boardName(nativeLanguage, learningLanguage), userId, json);
    }
    return board;
  }

  static String _boardName(String native, String learning) => 'symbols_board_${_code(native)}_${_code(learning)}';

  /// The board [userId] last got for the pair, from the device; null when there is none it can
  /// read. No request.
  Future<SymbolBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance
          .getParsed(_boardName(nativeLanguage, learningLanguage), userId, SymbolBoard.fromJson);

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
