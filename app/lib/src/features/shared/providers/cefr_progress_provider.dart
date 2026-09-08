import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/data/cefr_progress_service.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

/// Re-fetch hub/profile level badges after an XP-moving action.
///
/// No-ops when the provider is not in the tree (widget tests).
Future<void> refreshCefrProgress(BuildContext context) async {
  try {
    await context.read<CefrProgressProvider>().refresh();
  } on ProviderNotFoundException {
    return;
  }
}

/// Holds the vocabulary / theory / communication tracks for the current user
/// and learning language.
///
/// Cached per user + language: switching languages shows the cached pair at
/// once, then re-fetches so the top-bar badge matches the dropdown. Screens
/// that change a track (finished lesson, answered quiz, sent message, card
/// set change) call [refresh].
class CefrProgressProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  final LessonCompletionNotifier? _lessonCompletionNotifier;
  final UserCardsDataRefreshNotifier? _userCardsDataRefreshNotifier;
  final Future<CefrProgress> Function(String languageCode)? _loader;
  final Map<String, CefrProgress> _byKey = {};
  final Map<String, Future<void>> _inflight = {};
  String? _error;
  bool? _previousLoggedIn;
  String? _previousLearningLanguage;

  CefrProgressProvider(
    this._authProvider, {
    LessonCompletionNotifier? lessonCompletionNotifier,
    UserCardsDataRefreshNotifier? userCardsDataRefreshNotifier,
    @visibleForTesting
    Future<CefrProgress> Function(String languageCode)? loader,
  })  : _lessonCompletionNotifier = lessonCompletionNotifier,
        _userCardsDataRefreshNotifier = userCardsDataRefreshNotifier,
        _loader = loader {
    _authProvider.addListener(_onAuthChanged);
    _lessonCompletionNotifier?.addListener(_onXpInvalidated);
    _userCardsDataRefreshNotifier?.addListener(_onXpInvalidated);
    _previousLoggedIn = _authProvider.isLoggedIn;
    _previousLearningLanguage = _learningLanguage;
  }

  /// Lessons, quizzes, talks, card edits, and pull-to-refresh all move XP.
  void _onXpInvalidated() {
    Future.microtask(refresh);
  }

  String? get _learningLanguage {
    final code = _authProvider.currentUser?.langLearning?.trim().toLowerCase();
    if (code == null || code.isEmpty) return null;
    return code;
  }

  String? _keyFor(String languageCode) {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return null;
    return '$userId|$languageCode';
  }

  /// Last loaded tracks for the user's learning language, if any.
  CefrProgress? get progress {
    final code = _learningLanguage;
    if (code == null) return null;
    final key = _keyFor(code);
    return key == null ? null : _byKey[key];
  }

  /// True while the learning language's tracks are being fetched.
  bool get isLoading {
    final code = _learningLanguage;
    if (code == null) return false;
    final key = _keyFor(code);
    return key != null && _inflight.containsKey(key);
  }

  String? get error => _error;

  void _onAuthChanged() {
    final isLoggedIn = _authProvider.isLoggedIn;
    if (!isLoggedIn) {
      if (_previousLoggedIn == false) return;
      _previousLoggedIn = false;
      _previousLearningLanguage = null;
      _byKey.clear();
      _inflight.clear();
      _error = null;
      notifyListeners();
      return;
    }
    _previousLoggedIn = true;
    final code = _learningLanguage;
    final languageChanged = code != _previousLearningLanguage;
    _previousLearningLanguage = code;
    // Deferred so the fetch never notifies inside AuthProvider's own cycle.
    if (languageChanged) {
      // Swap in the other language's cache immediately, then re-fetch so the
      // hub badge is not stuck on the previous dropdown's XP.
      notifyListeners();
      Future.microtask(refresh);
      return;
    }
    Future.microtask(load);
  }

  /// Load the learning language's tracks unless they are already cached.
  Future<void> load({bool force = false}) async {
    final code = _learningLanguage;
    if (code == null || !_authProvider.isLoggedIn) return;
    final key = _keyFor(code);
    if (key == null) return;
    final pending = _inflight[key];
    if (pending != null) return pending;
    if (!force && _byKey.containsKey(key)) return;

    final fetch = _fetch(code, key);
    _inflight[key] = fetch;
    try {
      await fetch;
    } finally {
      if (identical(_inflight[key], fetch)) {
        _inflight.remove(key);
      }
    }
  }

  Future<void> _fetch(String code, String key) async {
    if (_byKey[key] == null) notifyListeners();
    try {
      final progress = _loader != null
          ? await _loader!(code)
          : await CefrProgressService.getMyProgress(
              languageCode: code,
            );
      _byKey[key] = progress;
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  /// Re-fetch after activity that moves a track.
  Future<void> refresh() => load(force: true);

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _lessonCompletionNotifier?.removeListener(_onXpInvalidated);
    _userCardsDataRefreshNotifier?.removeListener(_onXpInvalidated);
    super.dispose();
  }
}
