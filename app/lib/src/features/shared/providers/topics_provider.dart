import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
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

  /// What the kept Cards lists depend on of the decks last loaded; null before the first load.
  Set<Object>? _decks;

  final Future<List<Topic>> Function({int? userId}) _fetchTopics;

  /// [fetchTopics] replaces [TopicService.getTopics] in tests.
  TopicsProvider(
    this._authProvider, {
    @visibleForTesting Future<List<Topic>> Function({int? userId})? fetchTopics,
  }) : _fetchTopics = fetchTopics ?? TopicService.getTopics {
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
    // The previous user's decks are not this user's, also when this load fails.
    _topics = [];
    _decks = null;
    _loadTopics();
  }

  /// Shows [topics]. A deck followed, unfollowed, shared, moved, renamed or deleted since the last
  /// load, here or on another device, changes the cards: the kept Cards lists are due.
  void _setTopics(int? userId, List<Topic> topics) {
    final decks = {
      for (final t in topics)
        (t.id, t.name, t.icon, t.kind, t.userSubscribed, t.userShared, t.userShareStatus, t.userTopicOwner),
    };
    final before = _decks;
    _topics = topics;
    _decks = decks;
    if (userId != null && before != null && !setEquals(before, decks)) {
      unawaited(CardsListStore.markDue(userId));
    }
  }

  /// False once the user signed out, another signed in or their data was deleted since
  /// [userKey] was read: a load started for them is dropped.
  bool _isCurrentUser((int, int)? userKey) =>
      _authProvider.userDataKey == userKey;

  Future<void> _loadTopics({bool skipCache = false}) async {
    final userKey = _authProvider.userDataKey;
    final userId = _authProvider.currentUser?.id;
    _firstLoadCompleter ??= Completer<void>();

    if (!skipCache) {
      final cached = await ApiResponseCache.instance.get('topics', userId);
      if (!_isCurrentUser(userKey)) return;
      if (cached != null) {
        try {
          final list = jsonDecode(cached) as List<dynamic>?;
          if (list != null && list.isNotEmpty) {
            final topics = list
                .map((e) => Topic.fromJson(e as Map<String, dynamic>))
                .toList();
            _setTopics(userId, topics);
            _errorMessage = null;
            _isLoading = false;
            notifyListeners();
            _completeFirstLoad();
            // Background refresh from API; replace when done
            _fetchTopicsAndReplace(userId: userId, userKey: userKey);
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

    List<Topic>? topics;
    Object? error;
    try {
      topics = await _fetchTopics(userId: userId);
    } catch (e) {
      error = e;
    }
    // The load (started by the auth change) for the user there is now answers instead.
    if (!_isCurrentUser(userKey)) return;
    if (topics != null) {
      _setTopics(userId, topics);
      _errorMessage = null;
    } else {
      // Keep the topics there are: a flaky connection must not take every deck away.
      _errorMessage = toFriendlyNetworkMessage(
        error!,
        fallback: 'Could not load topics. Please try again.',
      );
    }
    _isLoading = false;
    notifyListeners();
    _completeFirstLoad();
    if (topics != null) await _cacheTopics(userId, topics);
  }

  Future<void> _fetchTopicsAndReplace({
    int? userId,
    required (int, int)? userKey,
  }) async {
    final List<Topic> topics;
    try {
      topics = await _fetchTopics(userId: userId);
    } catch (_) {
      return; // Keep the cached topics.
    }
    if (!_isCurrentUser(userKey)) return;
    _setTopics(userId, topics);
    _errorMessage = null;
    notifyListeners();
    await _cacheTopics(userId, topics);
  }

  Future<void> _cacheTopics(int? userId, List<Topic> topics) async {
    if (userId == null && topics.isEmpty) return;
    final payload = jsonEncode(topics.map((t) => t.toJson()).toList());
    await ApiResponseCache.instance.set('topics', userId, payload);
  }

  /// Manually refresh topics (e.g., after creating a new topic). Always loads from API.
  Future<void> refresh() async {
    // A deck was made, edited or moved: the pages the deck browsers kept are stale.
    TopicDecksBrowserCache.clear();
    await _loadTopics(skipCache: true);
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
}
