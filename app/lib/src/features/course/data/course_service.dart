import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/kept_board_helper.dart';

/// What [CourseService] needs from the network; replaced in tests.
abstract class CourseTransport {
  Future<dynamic> get(String path, {Map<String, String>? queryParameters});
  Future<dynamic> post(String path, {Object? body});
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters});
}

class ApiClientCourseTransport implements CourseTransport {
  const ApiClientCourseTransport();

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) =>
      ApiClient().get(path, queryParameters: queryParameters);

  @override
  Future<dynamic> post(String path, {Object? body}) => ApiClient().post(path, body: body);

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) =>
      ApiClient().delete(Uri(path: path, queryParameters: queryParameters).toString());
}

/// The theory-card course: the board, one card, a review of cards, and a reset of the progress.
class CourseService {
  const CourseService({CourseTransport transport = const ApiClientCourseTransport()}) : _transport = transport;

  final CourseTransport _transport;

  static String _code(String language) => language.trim().toLowerCase();

  /// `GET /course`: the goose board of a language pair. Kept on the device, [keptBoard] reads it.
  Future<ApiAnswer<CourseBoard>> board({
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.ask(
        _boardName(nativeLanguage, learningLanguage),
        () => _transport.get(
          '/course',
          queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
        ),
        CourseBoard.fromJson,
      );

  static String _boardName(String native, String learning) => 'course_board_${_code(native)}_${_code(learning)}';

  /// The board [userId] last got for the pair, from the device; null when there is none it can
  /// read. No request.
  Future<CourseBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      ApiResponseCache.instance.getParsed(_boardName(nativeLanguage, learningLanguage), userId, CourseBoard.fromJson);

  /// A lesson just done goes into the kept board of [userId] and the pair: its cards are [learned]
  /// or [reviewed] before the API says so ([writeLessonIntoKeptBoard]). No request.
  Future<void> patchKeptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    Set<int> learned = const {},
    Set<int> reviewed = const {},
  }) =>
      writeLessonIntoKeptBoard(
        _boardName(nativeLanguage, learningLanguage),
        userId: userId,
        cardsOf: (board) => jsonMaps(board['steps']),
        idKey: 'id',
        learned: learned,
        reviewed: reviewed,
      );

  /// `GET /course/status`: whether the pair has a course for the learner (a catalog with 20+ written
  /// cards: the server decides); the app's Vocabulary | Theory switch shows only then. Read only
  /// (`GET /course` pins a new learner's generation). An older API without the route (404) counts
  /// as no course.
  Future<bool> hasCourse({required String nativeLanguage, required String learningLanguage}) async {
    try {
      final data = await _transport.get(
        '/course/status',
        queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
      );
      return data is Map && data['has_course'] == true;
    } on NotFoundException {
      return false;
    }
  }

  /// The newer version of the pair's course the learner may start (`GET /course/status`); null
  /// when there is none ready, also from an older API that does not say.
  Future<int?> newGeneration({required String nativeLanguage, required String learningLanguage}) async {
    try {
      final data = await _transport.get(
        '/course/status',
        queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
      );
      final generation = data is Map ? data['new_generation'] : null;
      return generation is int ? generation : null;
    } on NotFoundException {
      return null;
    }
  }

  /// `DELETE /course/progress`: the learner's Course of a language pair starts over (deck and
  /// review bins; the cards stay). With [startNew] in the newer version ([newGeneration]); the
  /// server refuses, and keeps everything, when there is none.
  Future<void> resetProgress({
    required String nativeLanguage,
    required String learningLanguage,
    bool startNew = false,
  }) async {
    await _transport.delete(
      '/course/progress',
      queryParameters: {
        'native_language': _code(nativeLanguage),
        'learning_language': _code(learningLanguage),
        if (startNew) 'start_new': 'true',
      },
    );
  }

  /// `GET /course/cards/{id}`; null when the card is not available (a 404).
  Future<TheoryCard?> card(int id) async {
    try {
      final data = await _transport.get('/course/cards/$id');
      return TheoryCard.fromJson(Map<String, dynamic>.from(data as Map));
    } on NotFoundException {
      return null;
    }
  }

  /// `POST /course/review`: cards to go over, by ids or by what is due.
  Future<List<TheoryCard>> review({
    required String nativeLanguage,
    required String learningLanguage,
    List<int>? cardIds,
    String? topic,
    String? cefr,
    bool? dueOnly,
    int? maxN,
  }) async {
    final data = await _transport.post('/course/review', body: {
      'native_language': _code(nativeLanguage),
      'learning_language': _code(learningLanguage),
      if (cardIds != null) 'card_ids': cardIds,
      if (topic != null) 'topic': topic,
      if (cefr != null) 'cefr': cefr,
      if (dueOnly != null) 'due_only': dueOnly,
      if (maxN != null) 'max_n': maxN,
    });
    return [
      if (data is List)
        for (final item in data)
          if (item is Map) TheoryCard.fromJson(Map<String, dynamic>.from(item)),
    ];
  }
}

/// The app's course check for its Vocabulary | Theory switch (`StudyModeProvider`):
/// [CourseService.hasCourse], read only.
Future<bool> Function(String native, String learning) courseAvailabilityCheck([
  CourseService service = const CourseService(),
]) =>
    (native, learning) => service.hasCourse(nativeLanguage: native, learningLanguage: learning);
