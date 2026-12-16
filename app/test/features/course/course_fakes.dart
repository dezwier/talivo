import 'dart:async';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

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
  final _held = <String, Completer<CourseBoard>>{};
  Object? boardError;
  Object? reviewError;

  /// While set, `review` waits for it.
  Completer<void>? heldReview;

  static String pair(String native, String learning) => '$native-$learning';

  /// The next board asked for [native]-[learning] waits until [releaseBoard].
  void holdBoard(String native, String learning) => _held[pair(native, learning)] = Completer<CourseBoard>();

  void releaseBoard(String native, String learning, CourseBoard board) => _held.remove(pair(native, learning))!.complete(board);

  @override
  Future<CourseBoard> board({required String nativeLanguage, required String learningLanguage}) async {
    final key = pair(nativeLanguage, learningLanguage);
    boardCalls.add(key);
    final held = _held[key];
    if (held != null) return held.future;
    if (boardError != null) throw boardError!;
    return boards[key] ?? CourseBoard(nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  @override
  Future<TheoryCard?> card(int id) async => cards[id];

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
        for (final id in cardIds)
          if (cards[id] case final card?) card,
      ];
    }
    return due;
  }
}

CourseStep courseStep(
  int id, {
  String cefr = 'A1',
  bool hasCard = true,
  bool inDeck = false,
  int bin = 0,
  bool due = false,
  bool graduated = false,
  String? title,
}) =>
    CourseStep(
      id: id,
      name: 'morphology.article.point_$id',
      category: 'morphology',
      cefr: cefr,
      step: id,
      title: title ?? 'Card $id',
      hasCard: hasCard,
      inDeck: inDeck,
      leitnerBin: bin,
      due: due,
      graduated: graduated,
    );

CourseBoard courseBoard(List<CourseStep> steps, {String native = 'en', String learning = 'it'}) =>
    CourseBoard(nativeLanguage: native, learningLanguage: learning, hasGeneration: true, steps: steps);
