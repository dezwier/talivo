import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Provider exposing per-language practiced (`leitner_bin >= 1`) `user_lemma_script`
/// counts and summary-based sort metrics for the current user. Used to order
/// learning-language pickers and profile language cards consistently.
class LanguageActivityProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  Map<String, int> _counts = const {};
  Map<String, LanguageLearningSortMetrics> _sortMetrics = const {};
  bool _isLoading = false;
  bool? _previousLoggedIn;

  LanguageActivityProvider(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    if (_authProvider.isLoggedIn) {
      _previousLoggedIn = true;
      _load();
    }
  }

  Map<String, int> get counts => _counts;
  Map<String, LanguageLearningSortMetrics> get sortMetrics => _sortMetrics;
  bool get isLoading => _isLoading;

  void _onAuthChanged() {
    final isLoggedIn = _authProvider.isLoggedIn;
    if (_previousLoggedIn == isLoggedIn) return;
    _previousLoggedIn = isLoggedIn;
    if (isLoggedIn) {
      _load();
    } else {
      _counts = const {};
      _sortMetrics = const {};
      notifyListeners();
    }
  }

  Future<void> _load() async {
    if (!_authProvider.isLoggedIn) return;
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return;

    _isLoading = true;
    notifyListeners();
    try {
      final counts = await StatisticsService.getLanguageActivity();
      if (_authProvider.currentUser?.id != userId) return;

      final summaryResult = await StatisticsService.getLanguageSummaryStats(
        userId: userId,
      );
      if (_authProvider.currentUser?.id != userId) return;

      _counts = counts;
      if (summaryResult['success'] == true) {
        final stats = (summaryResult['data'] as SummaryStats).languageStats;
        _sortMetrics = sortMetricsFromLanguageStats(
          stats,
          activityCounts: counts,
        );
      } else {
        _sortMetrics = {
          for (final entry in counts.entries)
            entry.key: LanguageLearningSortMetrics.fromActivityCount(entry.value),
        };
      }
    } finally {
      if (_authProvider.currentUser?.id == userId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Manually refresh counts and sort metrics (e.g. after a lesson is completed).
  Future<void> refresh() async {
    await _load();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}
