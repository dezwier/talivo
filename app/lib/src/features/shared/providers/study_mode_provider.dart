import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/study_mode_store.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Whether [native]-[learning] has a course: at least one made theory card.
typedef CourseAvailabilityCheck = Future<bool> Function(String native, String learning);

/// Whether [learning] has symbols to learn (a script with its own symbol cards).
typedef SymbolsAvailabilityCheck = Future<bool> Function(String learning);

/// The app-wide [StudyMode] of the signed-in user's language pair.
///
/// Remembered on the device per user and pair ([StudyModeStore]); a pair that never picked one
/// shows the first mode it has, in the switch's order (Symbols, Words, Phrases, Rules).
/// Every pair has Words and Phrases. Rules (theory) needs a course and Symbols a script with symbol cards: [has] says whether the
/// pair has them (the last answer on this device at once, then the server's). A mode the pair
/// does not have is never shown. Another user or
/// another language starts over with that pair's own mode and answers.
class StudyModeProvider extends ChangeNotifier {
  StudyModeProvider(
    this._auth, {
    required CourseAvailabilityCheck hasCourse,
    SymbolsAvailabilityCheck? hasSymbols,
    StudyModeStore store = const StudyModeStore(),
  })  : _checkCourse = hasCourse,
        _checkSymbols = hasSymbols,
        _store = store {
    _auth.addListener(_sync);
    _sync();
  }

  final AuthProvider _auth;
  final CourseAvailabilityCheck _checkCourse;
  final SymbolsAvailabilityCheck? _checkSymbols;
  final StudyModeStore _store;

  _Pair? _pair;
  /// The mode picked for the pair; null: none yet, the first mode it has shows.
  StudyMode? _chosen;

  /// A mode asked for before it could be applied: before the user or the pair's remembered mode
  /// was known (a notification at cold start), or one the server has not answered for yet.
  StudyMode? _requested;

  /// The modes every pair has, without asking the server.
  static const Set<StudyMode> _always = {StudyMode.vocabulary, StudyMode.phrases};

  /// The modes beside [_always] the pair has.
  final Set<StudyMode> _has = {};

  /// The modes the server answered for (this pair).
  final Set<StudyMode> _checked = {};
  bool _ready = true;
  bool _checking = false;
  int _ticket = 0;
  Future<void>? _pending;
  bool _disposed = false;

  /// The modes the server is asked about.
  Iterable<StudyMode> get _askable =>
      [StudyMode.theory, if (_checkSymbols != null) StudyMode.symbols];

  /// Whether the pair has [mode]: Words and Phrases always.
  bool has(StudyMode mode) => _always.contains(mode) || _has.contains(mode);

  /// The modes the pair has, in the order the switch shows them.
  List<StudyMode> get modes => [
        for (final mode in StudyMode.values)
          if (has(mode)) mode,
      ];

  /// The mode the app shows: the picked one while the pair has it, else the first it has.
  StudyMode get mode {
    final chosen = _chosen;
    return chosen != null && has(chosen) ? chosen : modes.first;
  }

  /// The pair has a course.
  bool get hasCourse => has(StudyMode.theory);

  /// The pair's learning language has symbols.
  bool get hasSymbols => has(StudyMode.symbols);

  /// More than one mode to pick from: the switch shows.
  bool get hasChoice => modes.length > 1;

  /// The current pair's remembered mode is in. Until then [mode] is not the pair's yet: the home
  /// shell shows placeholders instead of building any mode's screens.
  bool get ready => _ready;

  /// Completes once the current pair's remembered mode and the server's answers are in (for tests).
  Future<void> get settled => _pending ?? Future<void>.value();

  /// Picks [mode] for the current pair and remembers it. Asked before the pair's remembered mode
  /// is in, it wins over it once it is; a mode the pair is not known to have waits for the
  /// server's answer, and does nothing for a pair without it.
  Future<void> select(StudyMode mode) async {
    final pair = _pair;
    if (pair == null || !_ready) {
      _requested = mode;
      return;
    }
    if (!has(mode)) {
      if (!_checked.contains(mode)) _requested = mode;
      return;
    }
    _requested = null;
    await _apply(pair, mode);
  }

  Future<void> _apply(_Pair pair, StudyMode mode) async {
    if (mode == _chosen) return;
    _chosen = mode;
    _notify();
    await _store.saveMode(pair.userId, pair.native, pair.learning, mode);
  }

  /// A waiting [_requested] once it can be applied: Words and Phrases at once, another mode when
  /// the pair has it.
  void _applyRequested(_Pair pair) {
    final requested = _requested;
    if (requested == null) return;
    if (!has(requested)) {
      if (_checked.contains(requested) || !_askable.contains(requested)) {
        _requested = null; // the pair has none: stays as it is
      }
      return;
    }
    _requested = null;
    unawaited(_apply(pair, requested));
  }

  void _sync() {
    final pair = _Pair.of(_auth.currentUser);
    if (pair == _pair) {
      // The same pair: a check that failed is tried again.
      if (pair != null && !_checked.containsAll(_askable) && !_checking) {
        _pending = _askServer(pair, _ticket);
      }
      return;
    }
    // A request made before anyone was signed in is for the first pair; another pair drops it.
    if (_pair != null) _requested = null;
    _pair = pair;
    final ticket = ++_ticket;
    _chosen = null;
    _has.clear();
    _checked.clear();
    _checking = false;
    _ready = pair == null;
    _notify();
    _pending = pair == null ? null : _load(pair, ticket);
  }

  Future<void> _load(_Pair pair, int ticket) async {
    try {
      final stored = await _store.read(pair.userId, pair.native, pair.learning);
      if (ticket != _ticket || _disposed) return;
      _chosen = stored.mode;
      if (stored.hasCourse ?? false) _has.add(StudyMode.theory);
      if (_checkSymbols != null && (stored.hasSymbols ?? false)) _has.add(StudyMode.symbols);
    } catch (_) {
      // Nothing remembered: the first mode the pair has.
    }
    if (ticket != _ticket || _disposed) return;
    _ready = true;
    _applyRequested(pair);
    _notify();
    await _askServer(pair, ticket);
  }

  Future<void> _askServer(_Pair pair, int ticket) async {
    _checking = true;
    try {
      await Future.wait([
        for (final mode in _askable)
          if (!_checked.contains(mode)) _ask(pair, ticket, mode),
      ]);
    } finally {
      if (ticket == _ticket) _checking = false;
    }
  }

  /// One mode's answer; offline or a server error keeps the last answer, and the next change of
  /// the user tries again.
  Future<void> _ask(_Pair pair, int ticket, StudyMode mode) async {
    try {
      final has = mode == StudyMode.symbols
          ? await _checkSymbols!(pair.learning)
          : await _checkCourse(pair.native, pair.learning);
      if (ticket != _ticket || _disposed) return;
      _checked.add(mode);
      if (has != _has.contains(mode)) {
        has ? _has.add(mode) : _has.remove(mode);
        _notify();
      }
      _applyRequested(pair);
      unawaited(mode == StudyMode.symbols
          ? _store.saveHasSymbols(pair.userId, pair.native, pair.learning, has)
          : _store.saveHasCourse(pair.userId, pair.native, pair.learning, has));
    } catch (_) {
      // The last answer stays.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_sync);
    super.dispose();
  }
}

/// A signed-in user's language pair, codes trimmed and lower-case; null without both languages.
@immutable
class _Pair {
  const _Pair(this.userId, this.native, this.learning);

  final int userId;
  final String native;
  final String learning;

  static _Pair? of(User? user) {
    if (user == null) return null;
    final native = user.langNative.trim().toLowerCase();
    final learning = (user.langLearning ?? '').trim().toLowerCase();
    if (native.isEmpty || learning.isEmpty) return null;
    return _Pair(user.id, native, learning);
  }

  @override
  bool operator ==(Object other) =>
      other is _Pair && other.userId == userId && other.native == native && other.learning == learning;

  @override
  int get hashCode => Object.hash(userId, native, learning);
}
