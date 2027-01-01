import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/theory_card_store.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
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
  const CourseService({
    CourseTransport transport = const ApiClientCourseTransport(),
    Future<bool> Function(int userId) mayFetch = LessonService.mayFetch,
  })  : _transport = transport,
        _mayFetch = mayFetch;

  final CourseTransport _transport;
  final Future<bool> Function(int userId) _mayFetch;

  /// The most cards one `POST /course/review` answers.
  static const reviewCardsPerRequest = 30;

  /// Cards kept for longer are fetched again: their text or question may be another by now.
  static const _cardsKeepFor = Duration(hours: 24);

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

  /// Holds back the board kept for [userId] and the pair ([holdBackKept]).
  static Future<void> holdBackKeptBoard(int userId, String native, String learning) =>
      holdBackKept(_boardName(native, learning), userId);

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

  /// Removes the board and the cards kept for [userId] and the pair: after a reset they say what is
  /// no longer so. No request.
  Future<void> forgetKept({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async {
    await ApiResponseCache.instance.remove(_boardName(nativeLanguage, learningLanguage), userId);
    await TheoryCardStore.remove(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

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
  }) async =>
      [
        for (final card in await reviewJson(
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          cardIds: cardIds,
          topic: topic,
          cefr: cefr,
          dueOnly: dueOnly,
          maxN: maxN,
        ))
          TheoryCard.fromJson(card),
      ];

  /// [review]'s cards as the API sends them, to keep.
  Future<List<Map<String, dynamic>>> reviewJson({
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
          if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  /// The cards of the pair on the device for [userId], by id ([keepCards]). No request.
  Future<Map<int, TheoryCard>> keptCards({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      TheoryCardStore.read(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);

  /// The next [keepCards] fetches every card again: a lesson that waits to be sent moves their
  /// questions on once the API has it. No request.
  Future<void> markKeptCardsOld({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) =>
      TheoryCardStore.markOld(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);

  /// Keeps the cards [ids] on the device, and no others: those not there yet are fetched, or all of
  /// them when they were last all fetched over a day ago (or [markKeptCardsOld]). With [again] exactly
  /// [ids] are fetched, and the other kept cards stay.
  ///
  /// One request of [reviewCardsPerRequest] cards after another, up to the first that fails; what
  /// came before it is kept. No request while a lesson waits to be sent ([LessonService.mayFetch],
  /// asked before each), nor once it is no longer [wanted] (another user or pair). Never throws.
  Future<void> keepCards({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    required List<int> ids,
    bool again = false,
    bool Function()? wanted,
  }) async {
    Future<void> put(List<Map<String, dynamic>> cards, {Set<int>? only, bool all = false}) => TheoryCardStore.put(
        userId: userId,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        cards: cards,
        only: only,
        all: all);
    try {
      if (ids.isEmpty || !await _mayFetch(userId)) return;
      final kept =
          await keptCards(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
      final writtenAt = await TheoryCardStore.writtenAt(
          userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
      final old = writtenAt != null && DateTime.now().difference(writtenAt) > _cardsKeepFor;
      final asked = again || old ? ids : [for (final id in ids) if (!kept.containsKey(id)) id];
      for (var start = 0; start < asked.length; start += reviewCardsPerRequest) {
        if (start > 0 && !await _mayFetch(userId)) return; // a lesson may have ended meanwhile
        if (wanted?.call() == false) return;
        final chunk = asked.skip(start).take(reviewCardsPerRequest).toList();
        final cards = await reviewJson(
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
          cardIds: chunk,
          maxN: chunk.length,
        );
        if (wanted?.call() == false) return;
        await put(cards);
      }
      if (again) return;
      final only = ids.toSet();
      if (old || !only.containsAll(kept.keys)) await put(const [], only: only, all: old);
    } catch (_) {
      // No connection: the next board asks for the rest.
    }
  }
}

/// The app's course check for its Vocabulary | Theory switch (`StudyModeProvider`):
/// [CourseService.hasCourse], read only.
Future<bool> Function(String native, String learning) courseAvailabilityCheck([
  CourseService service = const CourseService(),
]) =>
    (native, learning) => service.hasCourse(nativeLanguage: native, learningLanguage: learning);
