import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// A [CourseService] answering from memory. A board for a pair can be held back with [holdBoard]
/// to finish it later, out of order.
class FakeCourseService implements CourseService {
  FakeCourseService({Map<String, CourseBoard>? boards, Map<int, TheoryCard>? cards, List<TheoryCard>? due})
      : boards = boards ?? {},
        cards = cards ?? {},
        due = due ?? [];

  final Map<String, CourseBoard> boards;
  final Map<int, TheoryCard> cards;
  List<TheoryCard> due;
  final boardCalls = <String>[];
  final reviewCalls = <Map<String, Object?>>[];

  /// The ids asked one by one ([card]).
  final cardCalls = <int>[];
  final resetCalls = <String>[];
  Object? resetError;
  final _held = <String, Completer<CourseBoard>>{};
  Object? boardError;
  Object? reviewError;

  /// While set, `review` waits for it.
  Completer<void>? heldReview;

  static String pair(String native, String learning) => '$native-$learning';

  /// The boards on the device, by pair.
  final kept = <String, CourseBoard>{};

  @override
  Future<CourseBoard?> keptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
  }) async =>
      kept[pair(nativeLanguage, learningLanguage)];

  /// What lessons changed in the kept board.
  final patchCalls = <({int userId, String pair, Set<int> learned, Set<int> reviewed})>[];

  @override
  Future<void> patchKeptBoard({
    required int userId,
    required String nativeLanguage,
    required String learningLanguage,
    Set<int> learned = const {},
    Set<int> reviewed = const {},
  }) async =>
      patchCalls.add((
        userId: userId,
        pair: pair(nativeLanguage, learningLanguage),
        learned: learned,
        reviewed: reviewed,
      ));

  /// The next board asked for [native]-[learning] waits until [releaseBoard].
  void holdBoard(String native, String learning) => _held[pair(native, learning)] = Completer<CourseBoard>();

  /// Answers with [board], also a request that is made only after this.
  void releaseBoard(String native, String learning, CourseBoard board) {
    boards[pair(native, learning)] = board;
    _held.remove(pair(native, learning))!.complete(board);
  }

  @override
  Future<ApiAnswer<CourseBoard>> board({required String nativeLanguage, required String learningLanguage}) async =>
      (value: await _board(nativeLanguage, learningLanguage), outdated: (_) => false, keep: (_) async {});

  Future<CourseBoard> _board(String nativeLanguage, String learningLanguage) async {
    final key = pair(nativeLanguage, learningLanguage);
    boardCalls.add(key);
    final held = _held[key];
    if (held != null) return held.future;
    if (boardError != null) throw boardError!;
    return boards[key] ?? CourseBoard(nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  /// `GET /course/status` asked, per pair (never a board: the server's board pins).
  final statusCalls = <String>[];

  @override
  Future<bool> hasCourse({required String nativeLanguage, required String learningLanguage}) async {
    statusCalls.add(pair(nativeLanguage, learningLanguage));
    return boards[pair(nativeLanguage, learningLanguage)]?.steps.any((step) => step.hasCard) ?? false;
  }

  /// The newer version of the course that is ready; started, there is none left.
  int? newCourse;

  @override
  Future<int?> newGeneration({required String nativeLanguage, required String learningLanguage}) async => newCourse;

  @override
  Future<void> resetProgress({
    required String nativeLanguage,
    required String learningLanguage,
    bool startNew = false,
  }) async {
    resetCalls.add('${pair(nativeLanguage, learningLanguage)}${startNew ? ' new' : ''}');
    if (resetError != null) throw resetError!;
    newCourse = null;
  }

  @override
  Future<TheoryCard?> card(int id) async {
    cardCalls.add(id);
    return cards[id];
  }

  /// Answer a by-ids review in ascending id (course) order, as the server does, whatever was asked.
  bool inCourseOrder = false;

  @override
  Future<List<TheoryCard>> review({
    required String nativeLanguage,
    required String learningLanguage,
    List<int>? cardIds,
    String? topic,
    String? cefr,
    bool? dueOnly,
    int? maxN,
  }) async {
    reviewCalls.add({
      'native': nativeLanguage,
      'learning': learningLanguage,
      'card_ids': cardIds,
      'due_only': dueOnly,
      'max_n': maxN,
    });
    final held = heldReview;
    if (held != null) await held.future;
    if (reviewError != null) throw reviewError!;
    // By ids: the server's answer, here in the order asked (it answers in course order).
    if (cardIds != null) {
      return [
        for (final id in (inCourseOrder ? ([...cardIds]..sort()) : cardIds))
          if (cards[id] case final card?) card,
      ];
    }
    return due;
  }
}

CourseStep courseStep(
  int id, {
  String cefr = 'A1',
  String category = 'morphology',
  int? step,
  bool hasCard = true,
  bool inDeck = false,
  int bin = 0,
  bool due = false,
  bool graduated = false,
  bool locked = false,
  String? title,
  String? repetition,
}) =>
    CourseStep(
      id: id,
      name: '$category.article.point_$id',
      category: category,
      cefr: cefr,
      step: step ?? id,
      title: title ?? 'Card $id',
      hasCard: hasCard,
      inDeck: inDeck,
      leitnerBin: bin,
      due: due,
      graduated: graduated,
      locked: locked,
      repetition: repetition,
    );

CourseBoard courseBoard(List<CourseStep> steps,
        {String native = 'en', String learning = 'it', LeitnerSettings leitner = const LeitnerSettings()}) =>
    CourseBoard(nativeLanguage: native, learningLanguage: learning, hasGeneration: true, steps: steps, leitner: leitner);

/// An A1 level shaped like the real one, in catalog order (`step` = id): 4 introduction cards,
/// 10 sounds, 8 usage, 44 forms and 19 sentences (each in two runs, interleaved), 4 words and 2
/// conversation. [progress] sets a card's flags by id; the default is a fresh card.
List<CourseStep> a1LikeSteps({CourseStep Function(int id, String category)? progress}) {
  final runs = <(String, int)>[
    ('introduction', 4),
    ('phonology', 10),
    ('pragmatics', 8),
    ('morphology', 22),
    ('syntax', 10),
    ('morphology', 22),
    ('syntax', 9),
    ('lexicon_semantics', 4),
    ('discourse', 2),
  ];
  var id = 0;
  return [
    for (final (category, count) in runs)
      for (var i = 0; i < count; i++)
        () {
          id++;
          return progress?.call(id, category) ?? courseStep(id, category: category, title: '$category $id');
        }(),
  ];
}

/// Answers the audioplayers plugin channels with nothing, so a `LemmaAudioService.stop()` (the
/// lesson moving on) finds a player in a widget test. Call it in `setUp`.
void mockAudioPlayerChannels() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in ['xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
  }
  messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
    if (call.method == 'create') {
      final id = (call.arguments as Map)['playerId'];
      messenger.setMockMethodCallHandler(MethodChannel('xyz.luan/audioplayers/events/$id'), (call) async => null);
    }
    return null;
  });
}
