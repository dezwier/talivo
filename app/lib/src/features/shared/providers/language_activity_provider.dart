import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Provider exposing per-language practiced (`leitner_bin >= 1`) `user_lemma_script`
/// counts for the current user. Used to order learning-language pickers.
///
/// Sort metrics are derived from activity counts only. Profile summary stats
/// stay on the Profile tab so Learn-open does not fetch `/summary`.
class LanguageActivityProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  Map<String, int> _counts = const {};
  Map<String, LanguageLearningSortMetrics> _sortMetrics = const {};
  bool _isLoading = false;
  (int, int)? _previousUserKey;
  int? _loadedUserId;
  Future<void>? _inFlight;

  LanguageActivityProvider(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    _previousUserKey = _authProvider.userDataKey;
    if (_authProvider.isLoggedIn) _load();
  }

  Map<String, int> get counts => _counts;
  Map<String, LanguageLearningSortMetrics> get sortMetrics => _sortMetrics;
  bool get isLoading => _isLoading;

  void _onAuthChanged() {
    // Another user, sign-out or deleted data: start over.
    final userKey = _authProvider.userDataKey;
    if (userKey == _previousUserKey) return;
    _previousUserKey = userKey;
    _counts = const {};
    _sortMetrics = const {};
    _loadedUserId = null;
    notifyListeners();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (!_authProvider.isLoggedIn) return;
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return;
    if (!force && _loadedUserId == userId && _counts.isNotEmpty) {
      return;
    }
    final existing = _inFlight;
    if (existing != null) {
      await existing;
      return;
    }
    final task = () async {
      _isLoading = true;
      notifyListeners();
      try {
        final counts = await StatisticsService.getLanguageActivity();
        _counts = counts;
        _sortMetrics = {
          for (final entry in counts.entries)
            entry.key:
                LanguageLearningSortMetrics.fromActivityCount(entry.value),
        };
        _loadedUserId = userId;
      } finally {
        _isLoading = false;
        notifyListeners();
      }
    }();
    _inFlight = task;
    try {
      await task;
    } finally {
      if (identical(_inFlight, task)) {
        _inFlight = null;
      }
    }
  }

  /// Manually refresh counts (e.g. after deleting language progress).
  Future<void> refresh() async {
    await _load(force: true);
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}
