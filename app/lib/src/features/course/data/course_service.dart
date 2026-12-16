import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// What [CourseService] needs from the network; replaced in tests.
abstract class CourseTransport {
  Future<dynamic> get(String path, {Map<String, String>? queryParameters});
  Future<dynamic> post(String path, {Object? body});
}

class ApiClientCourseTransport implements CourseTransport {
  const ApiClientCourseTransport();

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) =>
      ApiClient().get(path, queryParameters: queryParameters);

  @override
  Future<dynamic> post(String path, {Object? body}) => ApiClient().post(path, body: body);
}

/// The theory-card course: the board, one card, and a review of cards.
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
