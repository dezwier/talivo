import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/study_mode_store.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Whether [native]-[learning] has a course: at least one made theory card.
typedef CourseAvailabilityCheck = Future<bool> Function(String native, String learning);

/// The app-wide [StudyMode] of the signed-in user's language pair.
///
/// Remembered on the device per user and pair ([StudyModeStore]), Vocabulary by default. Theory
/// needs a course: [hasCourse] says whether the pair has one (the last answer on this device at
/// once, then the server's), and without one the mode is Vocabulary and the switch is hidden.
/// Another user or another language starts over with that pair's own mode and course.
class StudyModeProvider extends ChangeNotifier {
  StudyModeProvider(
    this._auth, {
    required CourseAvailabilityCheck hasCourse,
    StudyModeStore store = const StudyModeStore(),
  })  : _check = hasCourse,
        _store = store {
    _auth.addListener(_sync);
    _sync();
  }

  final AuthProvider _auth;
  final CourseAvailabilityCheck _check;
  final StudyModeStore _store;

  _Pair? _pair;
  StudyMode _chosen = StudyMode.vocabulary;

  /// A mode asked for before it could be applied: before the user or the pair's remembered mode
  /// was known (a notification at cold start), or Theory before the server said there is a course.
  StudyMode? _requested;
  bool _hasCourse = false;
  bool _ready = true;
  bool _checked = false;
  bool _checking = false;
  int _ticket = 0;
  Future<void>? _pending;
  bool _disposed = false;

  /// The mode the app shows: Theory only while the pair has a course.
  StudyMode get mode => _hasCourse && _chosen == StudyMode.theory ? StudyMode.theory : StudyMode.vocabulary;

  /// The pair has a course: the switch shows.
  bool get hasCourse => _hasCourse;

  /// The current pair's remembered mode is in. Until then [mode] is not the pair's yet: the home
  /// shell shows placeholders instead of building either mode's screens.
  bool get ready => _ready;

  /// Completes once the current pair's remembered mode and course answer are in (for tests).
  Future<void> get settled => _pending ?? Future<void>.value();

  /// Picks [mode] for the current pair and remembers it. Asked before the pair's remembered mode
  /// is in, it wins over it once it is; Theory waits for the server's answer while the course is
  /// not known, and does nothing for a pair without one.
  Future<void> select(StudyMode mode) async {
    final pair = _pair;
    if (pair == null || !_ready) {
      _requested = mode;
      return;
    }
    if (mode == StudyMode.theory && !_hasCourse) {
      if (!_checked) _requested = mode;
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

  /// A waiting [_requested] once it can be applied: Vocabulary at once, Theory with a course.
  void _applyRequested(_Pair pair) {
    final requested = _requested;
    if (requested == null) return;
    if (requested == StudyMode.theory && !_hasCourse) {
      if (_checked) _requested = null; // no course: stays Vocabulary
      return;
    }
    _requested = null;
    unawaited(_apply(pair, requested));
  }

  void _sync() {
    final pair = _Pair.of(_auth.currentUser);
    if (pair == _pair) {
      // The same pair: a check that failed is tried again.
      if (pair != null && !_checked && !_checking) _pending = _askServer(pair, _ticket);
      return;
    }
    // A request made before anyone was signed in is for the first pair; another pair drops it.
    if (_pair != null) _requested = null;
    _pair = pair;
    final ticket = ++_ticket;
    _chosen = StudyMode.vocabulary;
    _hasCourse = false;
    _checked = false;
    _checking = false;
    _ready = pair == null;
    _notify();
    _pending = pair == null ? null : _load(pair, ticket);
  }

  Future<void> _load(_Pair pair, int ticket) async {
    try {
      final stored = await _store.read(pair.userId, pair.native, pair.learning);
      if (ticket != _ticket || _disposed) return;
      _chosen = stored.mode ?? StudyMode.vocabulary;
      _hasCourse = stored.hasCourse ?? false;
    } catch (_) {
      // Nothing remembered: Vocabulary until the server answers.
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
      final has = await _check(pair.native, pair.learning);
      if (ticket != _ticket || _disposed) return;
      _checked = true;
      if (has != _hasCourse) {
        _hasCourse = has;
        _notify();
      }
      _applyRequested(pair);
      unawaited(_store.saveHasCourse(pair.userId, pair.native, pair.learning, has));
    } catch (_) {
      // Offline or a server error: the last answer stays; the next change of the user tries again.
    } finally {
      if (ticket == _ticket) _checking = false;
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
