import 'dart:async';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/presentation/controllers/kept_board_controller.dart';

/// The Course tab's board ([KeptBoardController]): its levels, the path through them and the level
/// shown.
class CourseController extends KeptBoardController<CourseBoard> {
  CourseController({CourseService service = const CourseService(), super.mayFetch}) : _service = service;

  final CourseService _service;

  List<CourseLevel> _levels = const [];
  CoursePath _path = CoursePath.of(const []);
  String? _selectedCefr;

  List<CourseLevel> get levels => _levels;

  /// The levels as stops, one per category (a large category in parts).
  CoursePath get path => _path;

  /// The level whose board is shown.
  String? get selectedCefr => _selectedCefr;

  /// The board came back without any square: the course is still being made.
  bool get isEmpty => board?.steps.isEmpty ?? false;

  /// The stop to go to next: New learns its cards.
  CourseStop? get currentStop => _path.current;

  @override
  bool isHeldBack(CourseBoard board) => board.heldBack;

  @override
  Future<CourseBoard?> readKept(int userId, String native, String learning) =>
      _service.keptBoard(userId: userId, nativeLanguage: native, learningLanguage: learning);

  @override
  Future<ApiAnswer<CourseBoard>> fetch(String native, String learning) =>
      _service.board(nativeLanguage: native, learningLanguage: learning);

  /// The board whose cards were last fetched ahead.
  CourseBoard? _cardsKeptOf;

  /// Fetches the cards of the next lessons ahead ([courseCardIdsToKeep], whatever the filter), once
  /// for each board that came from the API.
  void keepLessonCards() {
    final (board, user, native, learning) = (this.board, userId, nativeLanguage, learningLanguage);
    if (board == null || user == null || native == null || learning == null) return;
    if (!boardIsFresh || identical(board, _cardsKeptOf)) return;
    _cardsKeptOf = board;
    unawaited(_service.keepCards(
      userId: user,
      nativeLanguage: native,
      learningLanguage: learning,
      ids: courseCardIdsToKeep(CourseLessonCounts.of(_levels, path: _path)),
      wanted: () => isCurrent(user, native, learning),
    ));
  }

  /// The card [id] of the learner's pair from the device; null when it is not kept.
  Future<TheoryCard?> keptCard(int id) async => (await keptCards())[id];

  /// The cards of the learner's pair on the device, by id.
  Future<Map<int, TheoryCard>> keptCards() async {
    final (user, native, learning) = (userId, nativeLanguage, learningLanguage);
    if (user == null || native == null || learning == null) return const {};
    return _service.keptCards(userId: user, nativeLanguage: native, learningLanguage: learning);
  }

  @override
  void boardChanged({required bool keepSelection}) {
    _levels = courseBoardLevels(board!);
    _path = CoursePath.of(_levels);
    final keep = keepSelection && _levels.any((level) => level.cefr == _selectedCefr);
    if (!keep) _selectedCefr = _path.current?.cefr ?? courseCurrentLevel(_levels);
  }

  @override
  void boardDropped() {
    _levels = const [];
    _path = CoursePath.of(const []);
    _selectedCefr = null;
  }

  /// With [restart] the same user and pair load as a new board, see [CourseController.restart].
  @override
  Future<void> resume({
    int? userId,
    required String? nativeLanguage,
    required String? learningLanguage,
    bool restart = false,
  }) =>
      restart && board != null && isCurrent(userId, nativeLanguage, learningLanguage)
          ? this.restart()
          : super.resume(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);

  /// Loads the board again as a new one: the level opens on the current stop, not on the level
  /// picked before (after a reset the course starts over).
  Future<void> restart() => refresh(keepSelection: false);

  /// Back to the level of the stop reached (the strip's level), else the first level not
  /// complete: the board page opens there, whatever level was looked at before.
  void showCurrentLevel() => selectLevel(_path.reached?.cefr ?? courseCurrentLevel(_levels) ?? '');

  void selectLevel(String cefr) {
    if (cefr.isEmpty || cefr == _selectedCefr) return;
    _selectedCefr = cefr;
    notifyListeners();
  }
}
