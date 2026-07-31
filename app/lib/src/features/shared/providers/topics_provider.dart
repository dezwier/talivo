import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

/// Provider that manages topics list and loading state.
/// Automatically reloads topics when the authenticated user changes.
class TopicsProvider extends ChangeNotifier {
  final AuthProvider _authProvider;
  List<Topic> _topics = [];
  bool _isLoading = false;
  String? _errorMessage;
  int? _previousUserId;
  bool _hasSeenAuthUserId = false;
  Completer<void>? _firstLoadCompleter;
  bool _firstLoadCompleted = false;
  int _loadGeneration = 0;

  TopicsProvider(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    _previousUserId = _authProvider.currentUser?.id;
    _hasSeenAuthUserId = true;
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

  bool _isStillForUser(int? userId, int generation) {
    return generation == _loadGeneration &&
        _authProvider.currentUser?.id == userId;
  }

  void _onAuthChanged() {
    final currentUserId = _authProvider.currentUser?.id;
    if (_hasSeenAuthUserId && _previousUserId == currentUserId) {
      return;
    }
    _hasSeenAuthUserId = true;
    _previousUserId = currentUserId;
    _loadTopics();
  }

  Future<void> _loadTopics({bool skipCache = false}) async {
    final userId = _authProvider.currentUser?.id;
    final generation = ++_loadGeneration;
    _firstLoadCompleter ??= Completer<void>();

    if (!skipCache) {
      final cached = await ApiResponseCache.instance.get('topics', userId);
      if (!_isStillForUser(userId, generation)) return;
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
            _fetchTopicsAndReplace(userId: userId, generation: generation);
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
      if (!_isStillForUser(userId, generation)) return;
      _topics = topics;
      _errorMessage = null;
      if (userId != null || topics.isNotEmpty) {
        final payload = jsonEncode(topics.map((t) => t.toJson()).toList());
        await ApiResponseCache.instance.set('topics', userId, payload);
      }
    } catch (e) {
      if (!_isStillForUser(userId, generation)) return;
      _errorMessage = toFriendlyNetworkMessage(
        e,
        fallback: 'Could not load topics. Please try again.',
      );
      _topics = [];
    } finally {
      if (_isStillForUser(userId, generation)) {
        _isLoading = false;
        notifyListeners();
        _completeFirstLoad();
      }
    }
  }

  Future<void> _fetchTopicsAndReplace({
    required int? userId,
    required int generation,
  }) async {
    try {
      final topics = await TopicService.getTopics(userId: userId);
      if (!_isStillForUser(userId, generation)) return;
      _topics = topics;
      _errorMessage = null;
      if (userId != null || topics.isNotEmpty) {
        final payload = jsonEncode(topics.map((t) => t.toJson()).toList());
        await ApiResponseCache.instance.set('topics', userId, payload);
      }
    } catch (_) {
      // Keep existing _topics; optional: set _errorMessage
    }
    if (_isStillForUser(userId, generation)) {
      notifyListeners();
    }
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
