import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/topic_update_notifier.dart';

class TopicsController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;
  
  List<Topic> _allTopics = [];
  List<Topic> _sharedTopics = []; // Topics shared by user
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingCounts = false;
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  bool? _previousLoginState;

  TopicsController(this._authProvider, this._topicsProvider) {
    _authProvider.addListener(_onAuthChanged);
    _topicsProvider.addListener(_onTopicsProviderChanged);
    TopicUpdateNotifier().addListener(_onTopicUpdateNotified);
  }

  // Getters
  List<Topic> get allTopics => _allTopics;
  List<Topic> get sharedTopics => _sharedTopics;
  Map<int, int> get topicCardCounts => _topicCardCounts;
  bool get isLoading => _isLoading;
  bool get isLoadingCounts => _isLoadingCounts;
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
    }

    if (_authProvider.isLoggedIn) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    _previousLoginState = _authProvider.isLoggedIn;

    if (!_hasLoadedOnce) {
      await loadTopics();
    }
  }

  /// Pull-to-refresh: fetch topics from API then sync to controller. Always bypasses cache.
  Future<void> refresh() async {
    await _topicsProvider.refresh();
    await loadTopics(showLoading: false);
  }

  /// Sync topic list from TopicsProvider (single app-wide source), then load
  /// card counts in background so the list appears first (staged load).
  Future<void> loadTopics({bool showLoading = true}) async {
    if (showLoading) {
      _isLoading = true;
    }
    _isLoadingCounts = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Wait for TopicsProvider to finish its load (e.g. after auth init)
      int waitCount = 0;
      while (_topicsProvider.isLoading && waitCount < 100) {
        await Future.delayed(const Duration(milliseconds: 50));
        waitCount++;
      }

      _allTopics = List<Topic>.from(_topicsProvider.topics);
      _sharedTopics = [];
      _errorMessage = _topicsProvider.errorMessage;
      if (showLoading) {
        _isLoading = false;
      }
      _hasLoadedOnce = true;
      notifyListeners();

      // Load card counts in background (step 2); UI already shows topic list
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

  Future<void> _loadAllCardCounts() async {
    final topicsToLoad = _allTopics.toList();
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

      final futures = topicsToLoad.map((topic) async {
        try {
          final result = await DictionaryService.instance.getDictionary(
            userId: topic.createdByUserId,
            page: 1,
            pageSize: 1,
            sortBy: 'alphabetical',
            visibleLanguageCodes: languagesToShow,
            topicIds: [topic.id],
            includeWithoutTopic: false,
          );

          return MapEntry(topic.id, result['total'] as int? ?? 0);
        } catch (e) {
          return MapEntry(topic.id, 0);
        }
      });

      final results = await Future.wait(futures);
      _topicCardCounts = Map<int, int>.fromEntries(results);
      _isLoadingCounts = false;
    } catch (e) {
      _isLoadingCounts = false;
    }
    notifyListeners();
  }

  void updateTopicInState(Topic updatedTopic, {bool notifyOthers = true}) {
    // Only update the topic in the list - this will automatically update categorization
    // without reloading card counts or other sections
    final index = _allTopics.indexWhere((t) => t.id == updatedTopic.id);
    if (index != -1) {
      // Create a new list to ensure Flutter detects the change
      _allTopics = List<Topic>.from(_allTopics);
      _allTopics[index] = updatedTopic;
    } else {
      // If topic is not in _allTopics yet (shouldn't happen, but just in case), add it
      _allTopics = List<Topic>.from(_allTopics)..add(updatedTopic);
    }
    notifyListeners();
    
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
      return {
        'created': <Topic>[],
        'shared': <Topic>[],
      };
    }

    final createdTopics = <Topic>[];
    final sharedTopics = <Topic>[];

    for (final topic in _allTopics) {
      if (topic.createdByUserId == currentUser.id) {
        createdTopics.add(topic);
      }
    }

    // Use the shared topics from API
    sharedTopics.addAll(_sharedTopics);

    return {
      'created': getSortedTopics(createdTopics),
      'shared': getSortedTopics(sharedTopics),
    };
  }

  /// Single merged list: created by me + shared with me only (no public topics I only follow).
  List<Topic> getMergedOwnTopics() {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return [];

    final seenIds = <int>{};
    final merged = <Topic>[];

    for (final topic in _allTopics) {
      final isCreated = topic.createdByUserId == currentUser.id;
      final isSharedWithMe = topic.userShared == true;
      if ((isCreated || isSharedWithMe) && !seenIds.contains(topic.id)) {
        seenIds.add(topic.id);
        merged.add(topic);
      }
    }

    return getSortedTopics(merged);
  }

  Map<String, List<Topic>> categorizeCommunityTopics() {
    final isLoggedIn = _authProvider.isLoggedIn;

    if (!isLoggedIn) {
      // When logged out, only show public topics
      final publicTopics = _allTopics
          .where((topic) => topic.visibility == 'public')
          .toList();
      return {
        'public': getSortedPublicTopics(publicTopics),
        'sharedWithMe': <Topic>[],
        'followed': <Topic>[],
      };
    }

    final publicTopics = <Topic>[];
    final sharedWithMe = <Topic>[];
    final followed = <Topic>[];

    for (final topic in _allTopics) {
      if (topic.visibility == 'public') {
        publicTopics.add(topic);
      }
      if (topic.userShared == true) {
        sharedWithMe.add(topic);
      }
      if (topic.userSubscribed == true) {
        followed.add(topic);
      }
    }

    return {
      'public': getSortedPublicTopics(publicTopics),
      'sharedWithMe': getSortedTopics(sharedWithMe),
      'followed': getSortedTopics(followed),
    };
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _topicsProvider.removeListener(_onTopicsProviderChanged);
    TopicUpdateNotifier().removeListener(_onTopicUpdateNotified);
    super.dispose();
  }
}

