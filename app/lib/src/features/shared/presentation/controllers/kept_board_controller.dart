import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// The board of the signed-in learner and their language pair, for a subject that builds its
/// lessons on the phone from one (Rules, Symbols): the board kept on the device shows at once, the
/// API's replaces it.
///
/// [setPair] follows the signed-in user and their languages: another user or pair drops the old
/// board at once and loads its own; a load that finishes after a newer one started is dropped, so
/// a slow answer for the previous language (or user) never lands on the new one. Nothing is
/// fetched while a board shows and a lesson waits to be sent ([LessonService.mayFetch]): the API
/// would answer with the state from before it. Without a signed-in user nothing is kept.
abstract class KeptBoardController<B> extends ChangeNotifier {
  KeptBoardController({Future<bool> Function(int userId)? mayFetch}) : _mayFetch = mayFetch ?? LessonService.mayFetch;

  final Future<bool> Function(int userId) _mayFetch;

  int? _userId;
  String? _native;
  String? _learning;
  B? _board;
  bool _fresh = false;
  bool _failed = false;
  bool _updating = false;
  bool _noneKept = false;
  bool _heldBack = false;
  int _ticket = 0;
  bool _disposed = false;

  /// The board on the device; null when there is none. No request.
  Future<B?> readKept(int userId, String native, String learning);

  /// The API's board; the controller keeps it on the device when it shows it.
  Future<ApiAnswer<B>> fetch(String native, String learning);

  /// Another [board] shows; with [keepSelection] what the learner picked on the last one stays.
  /// Throwing, it refuses the board: the one before is back, and told again.
  @protected
  void boardChanged({required bool keepSelection}) {}

  /// [board] is kept from before a language switch made without a connection.
  @protected
  bool isHeldBack(B board) => false;

  /// The board is gone (another user or pair): what the subject holds of it goes too.
  @protected
  void boardDropped() {}

  B? get board => _board;
  int? get userId => _userId;
  String? get nativeLanguage => _native;
  String? get learningLanguage => _learning;

  /// The board shown came from the API in this run; false for a kept one.
  bool get boardIsFresh => _fresh;

  /// New and Review do not start from the board shown: they wait for the API's.
  bool get heldBack => _heldBack;

  /// The board shown is held back as the kept one is, until the API's replaces it.
  void holdBack() => _heldBack = _board != null;

  /// A load runs: the API's board may still replace the one shown. What it ends on is told.
  bool get updating => _updating;

  /// The last load failed and there is no board to show.
  bool get failed => _failed;

  /// There is no board to show, nor one on the device: it takes the API. False until the device
  /// was looked at.
  bool get needsApi => _board == null && (_failed || _noneKept);

  static String? _code(String? language) {
    final code = language?.trim().toLowerCase();
    return code == null || code.isEmpty ? null : code;
  }

  @protected
  bool isCurrent(int? userId, String? nativeLanguage, String? learningLanguage) =>
      userId == _userId && _code(nativeLanguage) == _native && _code(learningLanguage) == _learning;

  /// Back on the tab: the same user and pair load again (a lesson may have moved the bins
  /// meanwhile), unless their first load still runs, and the kept board shows first (the lesson may
  /// have been written into it from another screen); a user or pair changed elsewhere loads only its
  /// own board.
  Future<void> resume({int? userId, required String? nativeLanguage, required String? learningLanguage}) {
    if (isCurrent(userId, nativeLanguage, learningLanguage)) {
      return _board == null && !_failed ? Future<void>.value() : _refresh(keptFirst: true);
    }
    return setPair(userId: userId, nativeLanguage: nativeLanguage, learningLanguage: learningLanguage);
  }

  /// Shows [userId]'s board of [nativeLanguage]-[learningLanguage]; the same again does nothing.
  Future<void> setPair({int? userId, required String? nativeLanguage, required String? learningLanguage}) async {
    if (isCurrent(userId, nativeLanguage, learningLanguage)) return;
    _reset(userId, _code(nativeLanguage), _code(learningLanguage));
    if (_native != null && _learning != null) await _load(keepSelection: false);
  }

  /// Drops everything shown unless it is [userId]'s: after a sign-out or another sign-in nothing
  /// of the previous user stays, and a load still running for them never lands. The next
  /// [resume] loads the board again.
  void forgetUnless(int? userId) {
    if (userId != _userId) _reset(userId, null, null);
  }

  void _reset(int? userId, String? native, String? learning) {
    _userId = userId;
    _native = native;
    _learning = learning;
    _ticket++;
    _board = null;
    _fresh = false;
    _failed = false;
    _updating = false;
    _noneKept = false;
    _heldBack = false;
    boardDropped();
    notifyListeners();
  }

  /// Loads the current pair's board again, keeping the one on screen meanwhile. Without
  /// [keepSelection] it opens as a new one.
  Future<void> refresh({bool keepSelection = true}) => _refresh(keepSelection: keepSelection);

  Future<void> _refresh({bool keepSelection = true, bool keptFirst = false}) async {
    if (_native == null || _learning == null) return;
    if (_board == null) {
      _failed = false;
      notifyListeners();
    }
    await _load(keepSelection: keepSelection, keptFirst: keptFirst);
  }

  /// Shows the board on the device as it is now (a lesson was written into it). No request; an
  /// answer asked for before this is dropped. False when none is kept that it can show.
  Future<bool> showKept() async {
    final (user, native, learning) = (_userId, _native, _learning);
    if (user == null || native == null || learning == null) return false;
    final ticket = _ticket;
    final kept = await _readKept(user, native, learning);
    if (kept == null || _disposed || !isCurrent(user, native, learning)) return false;
    final running = _updating;
    final dropsIt = ticket == _ticket; // a load started since then goes on
    if (dropsIt) _updating = false;
    final shown = _show(kept, fresh: false, keepSelection: true);
    if (!shown && dropsIt) _updating = running;
    if (shown && ticket == _ticket) _ticket++;
    return shown;
  }

  Future<B?> _readKept(int userId, String native, String learning) async {
    try {
      return await readKept(userId, native, learning);
    } catch (_) {
      return null; // unreadable: as if there is none
    }
  }

  Future<void> _load({required bool keepSelection, bool keptFirst = false}) async {
    final ticket = ++_ticket;
    _updating = true;
    final (user, native, learning) = (_userId, _native!, _learning!);
    bool dropped() => _disposed || ticket != _ticket;
    var keep = keepSelection;
    if (user != null && (keptFirst || _board == null)) {
      final kept = await _readKept(user, native, learning);
      if (dropped()) return;
      if (kept != null && _show(kept, fresh: false, keepSelection: keep)) keep = true;
      if (dropped()) return;
      if (_board == null && !_noneKept) {
        _noneKept = true;
        notifyListeners();
        if (dropped()) return;
      }
    }
    try {
      // Asked without a board too, since it sends what waits; then a no does not hold up the load.
      final may = user == null || await _mayFetch(user) || _board == null;
      if (dropped()) return;
      if (may) {
        final answer = await fetch(native, learning);
        if (dropped()) return;
        _updating = false;
        if (user != null && answer.outdated(user)) {
          // A lesson was written into the kept board since this was asked for: that board shows.
          final kept = await _readKept(user, native, learning);
          if (dropped()) return;
          if (kept != null && _show(kept, fresh: false, keepSelection: keep)) return;
        } else if (_show(answer.value, fresh: true, keepSelection: keep)) {
          if (user != null) await answer.keep(user);
          return;
        }
      }
    } catch (_) {
      if (dropped()) return;
    }
    // Nothing new: the board shown stays.
    _updating = false;
    _failed = _board == null;
    notifyListeners();
  }

  /// False, and nothing changed, for a board the subject cannot use.
  bool _show(B board, {required bool fresh, required bool keepSelection}) {
    final before = _board;
    _board = board;
    try {
      boardChanged(keepSelection: keepSelection);
    } catch (_) {
      _board = before;
      before == null ? boardDropped() : boardChanged(keepSelection: true);
      return false;
    }
    _fresh = fresh;
    _heldBack = isHeldBack(board);
    _failed = false;
    notifyListeners();
    return true;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
