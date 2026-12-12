import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_decks_browser_cache.dart';

/// Provider that manages topics list and loading state.
/// Automatically reloads topics when user logs in/out (not on auth init).
class TopicsProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  List<Topic> _topics = [];
  bool _isLoading = false;
  String? _errorMessage;
  (int, int)? _previousUserKey;
  Completer<void>? _firstLoadCompleter;
  bool _firstLoadCompleted = false;

  TopicsProvider(this._authProvider) {
    // The state this first load is for; later notifications reload only when it changes.
    _previousUserKey = _authProvider.userDataKey;
    _authProvider.addListener(_onAuthChanged);
    // Load topics initially (single load on app start)
    _loadTopics();
  }

  List<Topic> get topics => _topics;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Completes when the first load (from cache or API) has finished. One-shot.
  Future<void> get whenFirstLoadCompleted =>
      _firstLoadCompleter?.future ?? Future<void>.value();

  void _completeFirstLoad() {
    if (_firstLoadCompleter == null || _firstLoadCompleted) return;
    _firstLoadCompleted = true;
    if (!_firstLoadCompleter!.isCompleted) {
      _firstLoadCompleter!.complete();
    }
  }

  void _onAuthChanged() {
    // Reload only for another user or deleted data, not every auth notification.
    final userKey = _authProvider.userDataKey;
    if (userKey == _previousUserKey) return;
    _previousUserKey = userKey;
    TopicDecksBrowserCache.clear();
    _loadTopics();
  }

  Future<void> _loadTopics({bool skipCache = false}) async {
    final userId = _authProvider.currentUser?.id;
    _firstLoadCompleter ??= Completer<void>();

    if (!skipCache) {
      final cached = await ApiResponseCache.instance.get('topics', userId);
      if (cached != null) {
        try {
          final list = jsonDecode(cached) as List<dynamic>?;
          if (list != null && list.isNotEmpty) {
            final topics = list
                .map((e) => Topic.fromJson(e as Map<String, dynamic>))
                .toList();
            _topics = topics;
            _errorMessage = null;
            _isLoading = false;
            notifyListeners();
            _completeFirstLoad();
            // Background refresh from API; replace when done
            _fetchTopicsAndReplace(userId: userId);
            return;
          }
        } catch (_) {
          // Ignore cache parse errors; fall through to API load
        }
      }
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final topics = await TopicService.getTopics(userId: userId);
      _topics = topics;
      _errorMessage = null;
      if (userId != null || topics.isNotEmpty) {
        final payload = jsonEncode(topics.map((t) => t.toJson()).toList());
        await ApiResponseCache.instance.set('topics', userId, payload);
      }
    } catch (e) {
      _errorMessage = toFriendlyNetworkMessage(
        e,
        fallback: 'Could not load topics. Please try again.',
      );
      _topics = [];
    } finally {
      _isLoading = false;
      notifyListeners();
      _completeFirstLoad();
    }
  }

  Future<void> _fetchTopicsAndReplace({int? userId}) async {
    try {
      final topics = await TopicService.getTopics(userId: userId);
      _topics = topics;
      _errorMessage = null;
      if (userId != null || topics.isNotEmpty) {
        final payload = jsonEncode(topics.map((t) => t.toJson()).toList());
        await ApiResponseCache.instance.set('topics', userId, payload);
      }
    } catch (_) {
      // Keep existing _topics; optional: set _errorMessage
    }
    notifyListeners();
  }

  /// Manually refresh topics (e.g., after creating a new topic). Always loads from API.
  Future<void> refresh() async {
    await _loadTopics(skipCache: true);
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}
