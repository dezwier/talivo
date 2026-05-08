import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Provider exposing per-language practiced (`leitner_bin >= 1`) `user_lemma_script`
/// counts for the current user. Used to order learning-language pickers so the
/// user's actively-learning languages appear at the top.
class LanguageActivityProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  Map<String, int> _counts = const {};
  bool _isLoading = false;
  bool? _previousLoggedIn;

  LanguageActivityProvider(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    if (_authProvider.isLoggedIn) {
      _previousLoggedIn = true;
      _loadCounts();
    }
  }

  Map<String, int> get counts => _counts;
  bool get isLoading => _isLoading;

  void _onAuthChanged() {
    final isLoggedIn = _authProvider.isLoggedIn;
    if (_previousLoggedIn == isLoggedIn) return;
    _previousLoggedIn = isLoggedIn;
    if (isLoggedIn) {
      _loadCounts();
    } else {
      _counts = const {};
      notifyListeners();
    }
  }

  Future<void> _loadCounts() async {
    if (!_authProvider.isLoggedIn) return;
    _isLoading = true;
    notifyListeners();
    try {
      final result = await StatisticsService.getLanguageActivity();
      _counts = result;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Manually refresh counts (e.g. after a lesson is completed).
  Future<void> refresh() async {
    await _loadCounts();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}
