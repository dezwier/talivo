import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// The Course tab's board for the learner's language pair.
///
/// [setPair] follows the signed-in user's languages: a new pair drops the old board at once and
/// loads its own; a load that finishes after a newer one started is dropped, so a slow answer for
/// the previous language never lands on the new one. [refresh] reloads the same pair after an
/// answer, keeping the board on screen meanwhile.
class CourseController extends ChangeNotifier {
  CourseController({CourseService service = const CourseService()}) : _service = service;

  final CourseService _service;

  String? _native;
  String? _learning;
  CourseBoard? _board;
  List<CourseLevel> _levels = const [];
  String? _selectedCefr;
  bool _loading = false;
  bool _failed = false;
  int _ticket = 0;
  bool _disposed = false;

  CourseBoard? get board => _board;
  List<CourseLevel> get levels => _levels;

  /// The level whose board is shown.
  String? get selectedCefr => _selectedCefr;

  /// True while a pair's first board loads (not during a [refresh]).
  bool get loading => _loading;

  /// The last load failed and there is no board to show.
  bool get failed => _failed;

  /// The board came back without any square: the course is still being made.
  bool get isEmpty => _board != null && _board!.steps.isEmpty;

  /// The square to go to next.
  CourseStep? get nextStep => courseNextStep(_levels);

  int get dueCount => _board == null ? 0 : courseDueCount(_board!);

  static String? _code(String? language) {
    final code = language?.trim().toLowerCase();
    return code == null || code.isEmpty ? null : code;
  }

  /// Back on the tab: the same pair reloads the board shown (cards may have been answered in a
  /// lesson meanwhile); a pair changed elsewhere loads only its own board.
  Future<void> resume({required String? nativeLanguage, required String? learningLanguage}) {
    if (_code(nativeLanguage) == _native && _code(learningLanguage) == _learning) {
      return _board == null ? Future<void>.value() : refresh();
    }
    return setPair(nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  /// Shows the board of [nativeLanguage]-[learningLanguage]; the same pair again does nothing.
  Future<void> setPair({required String? nativeLanguage, required String? learningLanguage}) async {
    final native = _code(nativeLanguage);
    final learning = _code(learningLanguage);
    if (native == _native && learning == _learning) return;
    _native = native;
    _learning = learning;
    _ticket++;
    _board = null;
    _levels = const [];
    _selectedCefr = null;
    _failed = false;
    _loading = native != null && learning != null;
    _notify();
    if (_loading) await _load(keepSelection: false);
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

  void selectLevel(String cefr) {
    if (cefr == _selectedCefr) return;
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
      final keep = keepSelection && _levels.any((level) => level.cefr == _selectedCefr);
      if (!keep) _selectedCefr = courseCurrentLevel(_levels);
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
