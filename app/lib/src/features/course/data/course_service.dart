import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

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

  /// `GET /course`: the goose board of a language pair.
  Future<CourseBoard> board({required String nativeLanguage, required String learningLanguage}) async {
    final data = await _transport.get(
      '/course',
      queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
    );
    return CourseBoard.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Whether the pair has a course: its board has at least one made card (the app's
  /// Vocabulary | Theory switch shows only then).
  Future<bool> hasCourse({required String nativeLanguage, required String learningLanguage}) async {
    final course = await board(nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
    return course.steps.any((step) => step.hasCard);
  }

  /// `DELETE /course/progress`: the learner's Course of a language pair starts over (deck, review
  /// bins, practice stops; the cards stay).
  Future<void> resetProgress({required String nativeLanguage, required String learningLanguage}) async {
    await _transport.delete(
      '/course/progress',
      queryParameters: {'native_language': _code(nativeLanguage), 'learning_language': _code(learningLanguage)},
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
