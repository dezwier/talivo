import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/topic_update_notifier.dart';

class TopicsController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;

  static const int _initialPageSize = 3;
  /// When logged out, public section shows more by default (no "Your" section).
  static const int _initialPublicPageSizeLoggedOut = 7;
  static const int _loadMorePageSize = 5;

  List<Topic> _ownTopics = [];
  int _ownTotal = 0;
  List<Topic> _publicTopics = [];
  int _publicTotal = 0;
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingCounts = false;
  bool _isLoadingMoreOwn = false;
  bool _isLoadingMorePublic = false;
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  bool? _previousLoginState;
  bool _disposed = false;

  TopicsController(this._authProvider, this._topicsProvider) {
    _authProvider.addListener(_onAuthChanged);
    _topicsProvider.addListener(_onTopicsProviderChanged);
    TopicUpdateNotifier().addListener(_onTopicUpdateNotified);
  }

  static int _parseTotal(dynamic totalRaw, int fallback) {
    if (totalRaw is int) return totalRaw;
    if (totalRaw is num) return totalRaw.toInt();
    return fallback;
  }

  // Getters
  List<Topic> get ownTopics => _ownTopics;
  int get ownTotal => _ownTotal;
  /// Total count for "Your Topic Islands" section (from your-islands API).
  int get ownSectionTotal => _ownTotal;
  List<Topic> get publicTopics => _publicTopics;
  int get publicTotal => _publicTotal;
  /// True when more public topics can be loaded (length < total).
  bool get publicHasMore => _publicTopics.length < _publicTotal;
  Map<int, int> get topicCardCounts => _topicCardCounts;
  bool get isLoading => _isLoading;
  bool get isLoadingCounts => _isLoadingCounts;
  bool get isLoadingMoreOwn => _isLoadingMoreOwn;
  bool get isLoadingMorePublic => _isLoadingMorePublic;
  String? get errorMessage => _errorMessage;
  bool get hasLoadedOnce => _hasLoadedOnce;

  void _onTopicsProviderChanged() {
    // When TopicsProvider refreshes (e.g., after creating/deleting a topic), reload topics
    // Don't show loading spinner, just update in place
    // Note: Following/unfollowing topics should NOT trigger this - they use updateTopicInState directly
    if (_hasLoadedOnce) {
      loadTopics(showLoading: false);
    }
  }

  void _onTopicUpdateNotified() {
    // When a topic is updated (e.g., followed/unfollowed), update it in local state
    // without reloading everything
    final notifier = TopicUpdateNotifier();
    final updatedTopic = notifier.updatedTopic;
    if (updatedTopic != null) {
      updateTopicInState(updatedTopic, notifyOthers: false);
    }
  }

  void _onAuthChanged() {
    if (_hasLoadedOnce) {
      final currentLoginState = _authProvider.isLoggedIn;

      if (_previousLoginState != currentLoginState) {
        _previousLoginState = currentLoginState;
        loadTopics();
      }
    }
  }

  Future<void> waitForAuthAndLoadTopics() async {
    while (_authProvider.isInitializing) {
      await Future.delayed(const Duration(milliseconds: 50));
      if (_disposed) return;
    }

    if (_authProvider.isLoggedIn) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (_disposed) return;
    }

    _previousLoginState = _authProvider.isLoggedIn;

    if (!_hasLoadedOnce) {
      await loadTopics();
    }
  }

  /// Pull-to-refresh: reset to first page (3 items per section) and reload.
  /// Temporarily remove our listener so we don't run loadTopics twice (provider notifies during refresh()).
  Future<void> refresh() async {
    _topicsProvider.removeListener(_onTopicsProviderChanged);
    try {
      await _topicsProvider.refresh();
      await loadTopics(showLoading: false);
    } finally {
      _topicsProvider.addListener(_onTopicsProviderChanged);
    }
  }

  /// Load first page of topics (3 per section) from API, then card counts in background.
  Future<void> loadTopics({bool showLoading = true}) async {
    if (showLoading) {
      _isLoading = true;
    }
    _isLoadingCounts = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final isLoggedIn = _authProvider.isLoggedIn;
      final publicLimit = isLoggedIn ? _initialPageSize : _initialPublicPageSizeLoggedOut;
      final publicFuture = TopicService.getPublicTopicsPage(limit: publicLimit, offset: 0);
      final ownFuture = isLoggedIn
          ? TopicService.getYourTopicIslandsPage(limit: _initialPageSize, offset: 0)
          : Future<Map<String, dynamic>>.value({'topics': <Topic>[], 'total': 0});

      final results = await Future.wait<Map<String, dynamic>>([ownFuture, publicFuture]);
      final ownResult = results[0];
      final publicResult = results[1];

      _ownTopics = List<Topic>.from(ownResult['topics'] as List<dynamic>);
      _ownTotal = _parseTotal(ownResult['total'], _ownTopics.length);
      _publicTopics = List<Topic>.from(publicResult['topics'] as List<dynamic>);
      _publicTotal = _parseTotal(publicResult['total'], _publicTopics.length);

      if (showLoading) {
        _isLoading = false;
      }
      _hasLoadedOnce = true;
      notifyListeners();
      unawaited(_loadAllCardCounts());
    } catch (e) {
      _errorMessage = 'Error loading topics: ${e.toString()}';
      if (showLoading) {
        _isLoading = false;
      }
      _isLoadingCounts = false;
      notifyListeners();
    }
  }

  /// Load next page of "Your topic islands" (5 more). Call when user taps "Show more" on Your Topic Islands.
  Future<void> loadMoreOwnTopics() async {
    if (_isLoadingMoreOwn || _ownTopics.length >= _ownTotal) return;
    _isLoadingMoreOwn = true;
    notifyListeners();
    try {
      final result = await TopicService.getYourTopicIslandsPage(
        limit: _loadMorePageSize,
        offset: _ownTopics.length,
      );
      final newTopics = result['topics'] as List<dynamic>;
      _ownTopics = List<Topic>.from(_ownTopics)..addAll(newTopics.cast<Topic>());
      _ownTotal = _parseTotal(result['total'], _ownTopics.length);
      _isLoadingMoreOwn = false;
      notifyListeners();
      if (newTopics.isNotEmpty) {
        unawaited(_loadCardCountsForTopics(newTopics.cast<Topic>().toList()));
      }
    } catch (e) {
      _isLoadingMoreOwn = false;
      notifyListeners();
    }
  }

  /// Load next page of public topics (5 more). Call when user taps "Show more" on Public Topic Islands.
  Future<void> loadMorePublicTopics() async {
    if (_isLoadingMorePublic || _publicTopics.length >= _publicTotal) return;
    _isLoadingMorePublic = true;
    notifyListeners();
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _loadMorePageSize,
        offset: _publicTopics.length,
      );
      final newTopics = result['topics'] as List<dynamic>;
      _publicTopics = List<Topic>.from(_publicTopics)..addAll(newTopics.cast<Topic>());
      _publicTotal = _parseTotal(result['total'], _publicTopics.length);
      _isLoadingMorePublic = false;
      notifyListeners();
      if (newTopics.isNotEmpty) {
        unawaited(_loadCardCountsForTopics(newTopics.cast<Topic>().toList()));
      }
    } catch (e) {
      _isLoadingMorePublic = false;
      notifyListeners();
    }
  }

  Future<void> _loadAllCardCounts() async {
    final topicsToLoad = <Topic>[..._ownTopics, ..._publicTopics];
    if (topicsToLoad.isEmpty) {
      _isLoadingCounts = false;
      notifyListeners();
      return;
    }

    try {
      final currentUser = _authProvider.currentUser;

      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) {
          languagesToShow.add(nativeLang);
        }
        if (learningLang != null &&
            learningLang.isNotEmpty &&
            learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }

      final topicUserPairs = topicsToLoad.map((t) => MapEntry(t.id, t.createdByUserId as int?)).toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );
      final countsMap = result?['counts'] as Map<String, int>?;
      _topicCardCounts = countsMap != null
          ? Map<int, int>.fromEntries(countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)))
          : <int, int>{};
      _isLoadingCounts = false;
    } catch (e) {
      _isLoadingCounts = false;
    }
    notifyListeners();
  }

  /// Load card counts for [topics] and merge into _topicCardCounts (e.g. after load more).
  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final currentUser = _authProvider.currentUser;
      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) languagesToShow.add(nativeLang);
        if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) languagesToShow.add('en');

      final topicUserPairs = topics.map((t) => MapEntry(t.id, t.createdByUserId as int?)).toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );
      final countsMap = result?['counts'] as Map<String, int>?;
      if (countsMap != null) {
        final newCounts = Map<int, int>.fromEntries(countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)));
        _topicCardCounts = Map<int, int>.from(_topicCardCounts)..addAll(newCounts);
      }
      notifyListeners();
    } catch (_) {}
  }

  void updateTopicInState(Topic updatedTopic, {bool notifyOthers = true}) {
    final ownIndex = _ownTopics.indexWhere((t) => t.id == updatedTopic.id);
    if (ownIndex != -1) {
      _ownTopics = List<Topic>.from(_ownTopics);
      _ownTopics[ownIndex] = updatedTopic;
      notifyListeners();
    } else {
      final publicIndex = _publicTopics.indexWhere((t) => t.id == updatedTopic.id);
      if (publicIndex != -1) {
        _publicTopics = List<Topic>.from(_publicTopics);
        _publicTopics[publicIndex] = updatedTopic;
        notifyListeners();
      }
    }
    
    // Notify other tabs about the update (without triggering full reload)
    if (notifyOthers) {
      TopicUpdateNotifier().notifyTopicUpdated(updatedTopic);
      // Also refresh TopicsProvider to notify dictionary and learn pages
      // Temporarily remove our listener to prevent triggering a full reload in this screen
      _topicsProvider.removeListener(_onTopicsProviderChanged);
      _topicsProvider.refresh().then((_) {
        // Re-add listener after refresh completes
        _topicsProvider.addListener(_onTopicsProviderChanged);
      });
    }
  }

  List<Topic> getSortedTopics(List<Topic> topics) {
    final sorted = List<Topic>.from(topics);
    sorted.sort((a, b) {
      final followersComparison =
          b.subscribedCount.compareTo(a.subscribedCount);
      if (followersComparison != 0) return followersComparison;

      final aCount = _topicCardCounts[a.id] ?? 0;
      final bCount = _topicCardCounts[b.id] ?? 0;
      return bCount.compareTo(aCount);
    });
    return sorted;
  }

  /// Sort public topics: following first, then by follower count desc, then card count desc.
  List<Topic> getSortedPublicTopics(List<Topic> topics) {
    final sorted = List<Topic>.from(topics);
    sorted.sort((a, b) {
      final aFollowed = a.userSubscribed == true ? 1 : 0;
      final bFollowed = b.userSubscribed == true ? 1 : 0;
      final followComparison = bFollowed.compareTo(aFollowed);
      if (followComparison != 0) return followComparison;

      final followersComparison =
          b.subscribedCount.compareTo(a.subscribedCount);
      if (followersComparison != 0) return followersComparison;

      final aCount = _topicCardCounts[a.id] ?? 0;
      final bCount = _topicCardCounts[b.id] ?? 0;
      return bCount.compareTo(aCount);
    });
    return sorted;
  }

  Map<String, List<Topic>> categorizeOwnTopics() {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) {
      return {'created': <Topic>[], 'shared': <Topic>[]};
    }
    final created = _ownTopics.where((t) => t.createdByUserId == currentUser.id).toList();
    final shared = _ownTopics.where((t) => t.userShared == true).toList();
    return {
      'created': getSortedTopics(created),
      'shared': getSortedTopics(shared),
    };
  }

  /// List for "Your Topic Islands" (from your-islands API: own public, shared-with-me, own private, pre-sorted).
  List<Topic> getMergedOwnTopics() {
    return List<Topic>.from(_ownTopics);
  }

  Map<String, List<Topic>> categorizeCommunityTopics() {
    final isLoggedIn = _authProvider.isLoggedIn;
    if (!isLoggedIn) {
      final public = _publicTopics.where((t) => t.visibility == 'public').toList();
      return {
        'public': List<Topic>.from(public),
        'sharedWithMe': <Topic>[],
        'followed': <Topic>[],
      };
    }
    final public = _publicTopics.where((t) => t.visibility == 'public').toList();
    final sharedWithMe = _publicTopics.where((t) => t.userShared == true).toList();
    final followed = _publicTopics.where((t) => t.userSubscribed == true).toList();
    return {
      'public': List<Topic>.from(public),
      'sharedWithMe': getSortedTopics(sharedWithMe),
      'followed': getSortedTopics(followed),
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _authProvider.removeListener(_onAuthChanged);
    _topicsProvider.removeListener(_onTopicsProviderChanged);
    TopicUpdateNotifier().removeListener(_onTopicUpdateNotified);
    super.dispose();
  }
}

