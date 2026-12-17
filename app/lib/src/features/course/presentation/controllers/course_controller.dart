import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// The Course tab's board for the signed-in learner and their language pair.
///
/// [setPair] follows the signed-in user and their languages: another user or a new pair drops the
/// old board at once and loads its own; a load that finishes after a newer one started is dropped,
/// so a slow answer for the previous language (or user) never lands on the new one. [refresh]
/// reloads the same pair after an answer, keeping the board on screen meanwhile. [forgetUnless]
/// drops the board of a user who signed out, also while the tab is not shown.
class CourseController extends ChangeNotifier {
  CourseController({CourseService service = const CourseService()}) : _service = service;

  final CourseService _service;

  int? _userId;
  String? _native;
  String? _learning;
  CourseBoard? _board;
  List<CourseLevel> _levels = const [];
  CoursePath _path = CoursePath.of(const []);
  String? _selectedCefr;
  bool _loading = false;
  bool _failed = false;
  int _ticket = 0;
  bool _disposed = false;

  CourseBoard? get board => _board;
  List<CourseLevel> get levels => _levels;

  /// The levels as stops: category stops with practice stops between them.
  CoursePath get path => _path;

  /// The level whose board is shown.
  String? get selectedCefr => _selectedCefr;

  /// True while a pair's first board loads (not during a [refresh]).
  bool get loading => _loading;

  /// The last load failed and there is no board to show.
  bool get failed => _failed;

  /// The board came back without any square: the course is still being made.
  bool get isEmpty => _board != null && _board!.steps.isEmpty;

  /// The stop to go to next: New learns its cards.
  CourseStop? get currentStop => _path.current;

  static String? _code(String? language) {
    final code = language?.trim().toLowerCase();
    return code == null || code.isEmpty ? null : code;
  }

  /// Back on the tab: the same user and pair reload the board shown (cards may have been answered
  /// in a lesson meanwhile; with [restart] as a new board, see [restart]); a user or pair changed elsewhere loads only its own board.
  Future<void> resume({
    int? userId,
    required String? nativeLanguage,
    required String? learningLanguage,
    bool restart = false,
  }) {
    if (_same(userId, nativeLanguage, learningLanguage)) {
      if (_board == null) return Future<void>.value();
      return restart ? this.restart() : refresh();
    }
    return setPair(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  /// Shows [userId]'s board of [nativeLanguage]-[learningLanguage]; the same again does nothing.
  Future<void> setPair({int? userId, required String? nativeLanguage, required String? learningLanguage}) async {
    if (_same(userId, nativeLanguage, learningLanguage)) return;
    _reset(userId, _code(nativeLanguage), _code(learningLanguage));
    if (_loading) await _load(keepSelection: false);
  }

  /// Drops everything shown unless it is [userId]'s: after a sign-out or another sign-in nothing
  /// of the previous user stays, and a load still running for them never lands. The next
  /// [resume] loads the board again.
  void forgetUnless(int? userId) {
    if (userId == _userId) return;
    _reset(userId, null, null);
  }

  bool _same(int? userId, String? nativeLanguage, String? learningLanguage) =>
      userId == _userId && _code(nativeLanguage) == _native && _code(learningLanguage) == _learning;

  void _reset(int? userId, String? native, String? learning) {
    _userId = userId;
    _native = native;
    _learning = learning;
    _ticket++;
    _board = null;
    _levels = const [];
    _path = CoursePath.of(const []);
    _selectedCefr = null;
    _failed = false;
    _loading = native != null && learning != null;
    _notify();
  }

  /// Loads the current pair's board again (after an answer, a review, coming back to the tab).
  Future<void> refresh() async {
    if (_native == null || _learning == null) return;
    if (_board == null) {
      _loading = true;
      _failed = false;
      _notify();
    }
    await _load(keepSelection: true);
  }

  /// Loads the board again as a new one: the level opens on the current stop, not on the level
  /// picked before (after a reset the course starts over).
  Future<void> restart() async {
    if (_native == null || _learning == null) return;
    await _load(keepSelection: false);
  }

  /// Back to the level of the stop reached (the strip's level), else the first level not
  /// complete: the board page opens there, whatever level was looked at before.
  void showCurrentLevel() => selectLevel(_path.reached?.cefr ?? courseCurrentLevel(_levels) ?? '');

  void selectLevel(String cefr) {
    if (cefr.isEmpty || cefr == _selectedCefr) return;
    _selectedCefr = cefr;
    _notify();
  }

  Future<void> _load({required bool keepSelection}) async {
    final ticket = ++_ticket;
    final native = _native!;
    final learning = _learning!;
    try {
      final board = await _service.board(nativeLanguage: native, learningLanguage: learning);
      if (ticket != _ticket || _disposed) return;
      _board = board;
      _levels = courseBoardLevels(board);
      _path = CoursePath.of(_levels);
      final keep = keepSelection && _levels.any((level) => level.cefr == _selectedCefr);
      if (!keep) _selectedCefr = _path.current?.cefr ?? courseCurrentLevel(_levels);
      _failed = false;
    } catch (_) {
      if (ticket != _ticket || _disposed) return;
      // A failed refresh keeps the board it has.
      _failed = _board == null;
    }
    _loading = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
