import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/cefr_progress_service.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

/// Holds the vocabulary / theory / communication tracks for the current user
/// and learning language.
///
/// Cached per user + language: switching languages loads the new pair and keeps
/// the previous one for when the user switches back. Screens that change a
/// track (finished lesson, answered quiz, sent message) call [refresh].
class CefrProgressProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  final LessonCompletionNotifier? _lessonCompletionNotifier;
  final Map<String, CefrProgress> _byKey = {};
  final Set<String> _loadingKeys = {};
  String? _error;
  bool? _previousLoggedIn;

  CefrProgressProvider(
    this._authProvider, {
    LessonCompletionNotifier? lessonCompletionNotifier,
  }) : _lessonCompletionNotifier = lessonCompletionNotifier {
    _authProvider.addListener(_onAuthChanged);
    _lessonCompletionNotifier?.addListener(_onLessonCompleted);
    _previousLoggedIn = _authProvider.isLoggedIn;
  }

  /// Lessons, practice, and read articles all move the vocabulary and theory
  /// tracks, so a completed lesson invalidates the cached counts.
  void _onLessonCompleted() {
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
    return key != null && _loadingKeys.contains(key);
  }

  String? get error => _error;

  void _onAuthChanged() {
    final isLoggedIn = _authProvider.isLoggedIn;
    if (!isLoggedIn) {
      if (_previousLoggedIn == false) return;
      _previousLoggedIn = false;
      _byKey.clear();
      _loadingKeys.clear();
      _error = null;
      notifyListeners();
      return;
    }
    _previousLoggedIn = true;
    // Also covers a learning-language switch: load() no-ops when cached.
    // Deferred so the fetch never notifies inside AuthProvider's own cycle.
    Future.microtask(load);
  }

  /// Load the learning language's tracks unless they are already cached.
  Future<void> load({bool force = false}) async {
    final code = _learningLanguage;
    if (code == null || !_authProvider.isLoggedIn) return;
    final key = _keyFor(code);
    if (key == null) return;
    if (_loadingKeys.contains(key)) return;
    if (!force && _byKey.containsKey(key)) return;

    _loadingKeys.add(key);
    if (_byKey[key] == null) notifyListeners();
    try {
      final progress = await CefrProgressService.getMyProgress(
        languageCode: code,
      );
      _byKey[key] = progress;
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _loadingKeys.remove(key);
      notifyListeners();
    }
  }

  /// Re-fetch after activity that moves a track.
  Future<void> refresh() => load(force: true);

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _lessonCompletionNotifier?.removeListener(_onLessonCompleted);
    super.dispose();
  }
}
