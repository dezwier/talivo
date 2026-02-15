import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Provider that manages topics list and loading state.
/// Automatically reloads topics when user logs in/out (not on auth init).
class TopicsProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  List<Topic> _topics = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool? _previousLoggedIn;

  TopicsProvider(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    // Load topics initially (single load on app start)
    _loadTopics();
  }

  List<Topic> get topics => _topics;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void _onAuthChanged() {
    // Only reload when login state actually changes (not when auth finishes initialising)
    final isLoggedIn = _authProvider.isLoggedIn;
    if (_previousLoggedIn != null && _previousLoggedIn == isLoggedIn) {
      return;
    }
    _previousLoggedIn = isLoggedIn;
    _loadTopics();
  }

  Future<void> _loadTopics() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final userId = _authProvider.currentUser?.id;
      final topics = await TopicService.getTopics(userId: userId);
      _topics = topics;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load topics: ${e.toString()}';
      _topics = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Manually refresh topics (e.g., after creating a new topic)
  Future<void> refresh() async {
    await _loadTopics();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}

