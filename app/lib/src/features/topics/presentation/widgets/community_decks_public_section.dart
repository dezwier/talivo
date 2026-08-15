part of 'community_decks_drawer.dart';

class _PublicDeckBucket {
  final String wordType;
  List<Topic> topics = [];
  int total = 0;
  bool isLoadingMore = false;

  _PublicDeckBucket({required this.wordType});

  bool get hasMore => topics.length < total;
}

class CommunityDecksCardSection extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final ValueChanged<Topic>? onTopicUpdated;

  const CommunityDecksCardSection({
    super.key,
    this.padding = EdgeInsets.zero,
    this.onTopicUpdated,
  });

  @override
  State<CommunityDecksCardSection> createState() =>
      _CommunityDecksCardSectionState();
}

class _CommunityDecksCardSectionState extends State<CommunityDecksCardSection> {
  static const int _initialPageSize = 5;
  static const int _loadMorePageSize = 5;

  final _sentencesBucket = _PublicDeckBucket(wordType: 'sentences');
  final _wordsBucket = _PublicDeckBucket(wordType: 'words');
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  String? _errorMessage;
  AuthProvider? _authProvider;
  int? _boundUserId;
  bool _didBindUser = false;

  List<Topic> get _allTopics =>
      [..._sentencesBucket.topics, ..._wordsBucket.topics];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!identical(_authProvider, auth)) {
      _authProvider?.removeListener(_onAuthChanged);
      _authProvider = auth;
      _authProvider!.addListener(_onAuthChanged);
    }
    _bindUser(_authProvider!.currentUser?.id);
  }

  void _onAuthChanged() {
    _bindUser(_authProvider?.currentUser?.id);
  }

  void _bindUser(int? userId) {
    if (_didBindUser && _boundUserId == userId) return;
    _didBindUser = true;
    _boundUserId = userId;
    if (TopicDecksBrowserCache.communityReadyFor(userId)) {
      _restoreFromCache();
      _isLoading = false;
      if (mounted) setState(() {});
      if (!topicCountsCoverTopics(_topicCardCounts, _allTopics)) {
        _loadAllCardCounts();
      }
    } else {
      _loadCommunityDecks();
    }
  }

  @override
  void dispose() {
    _authProvider?.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _restoreFromCache() {
    _sentencesBucket.topics = List<Topic>.from(
      TopicDecksBrowserCache.communityByType['sentences']!,
    );
    _sentencesBucket.total =
        TopicDecksBrowserCache.communityTotalByType['sentences']!;
    _wordsBucket.topics =
        List<Topic>.from(TopicDecksBrowserCache.communityByType['words']!);
    _wordsBucket.total = TopicDecksBrowserCache.communityTotalByType['words']!;
    _topicCardCounts =
        Map<int, int>.from(TopicDecksBrowserCache.communityCounts!);
  }

  void _writeTopicsCache() {
    if (!_isBoundToCurrentUser()) return;
    TopicDecksBrowserCache.communityOwnerUserId = _boundUserId;
    TopicDecksBrowserCache.communityByType['sentences'] =
        List<Topic>.from(_sentencesBucket.topics);
    TopicDecksBrowserCache.communityTotalByType['sentences'] =
        _sentencesBucket.total;
    TopicDecksBrowserCache.communityByType['words'] =
        List<Topic>.from(_wordsBucket.topics);
    TopicDecksBrowserCache.communityTotalByType['words'] = _wordsBucket.total;
  }

  void _writeCache() {
    _writeTopicsCache();
    if (_topicCardCounts.isNotEmpty) {
      TopicDecksBrowserCache.communityCounts =
          Map<int, int>.from(_topicCardCounts);
    }
  }

  bool _isBoundToCurrentUser() {
    return _authProvider?.currentUser?.id == _boundUserId;
  }

  Future<void> _loadCommunityDecks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait<Map<String, dynamic>>([
        TopicService.getPublicTopicsPage(
          limit: _initialPageSize,
          offset: 0,
          wordType: 'sentences',
        ),
        TopicService.getPublicTopicsPage(
          limit: _initialPageSize,
          offset: 0,
          wordType: 'words',
        ),
      ]);
      if (!mounted) return;
      if (!_isBoundToCurrentUser()) return;
      _applyPageResult(_sentencesBucket, results[0]);
      _applyPageResult(_wordsBucket, results[1]);
      _writeTopicsCache();
      await _loadAllCardCounts();
      if (!mounted) return;
      if (!_isBoundToCurrentUser()) return;
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = toFriendlyNetworkMessage(
          e,
          fallback: AppLocalizations.of(context)!.topicsErrorLoadingItems,
        );
        _isLoading = false;
      });
    }
  }

  void _applyPageResult(_PublicDeckBucket bucket, Map<String, dynamic> result) {
    final topics = List<Topic>.from(result['topics'] as List<dynamic>);
    final totalRaw = result['total'];
    bucket.topics = topics;
    bucket.total = totalRaw is int
        ? totalRaw
        : (totalRaw is num ? totalRaw.toInt() : topics.length);
  }

  Future<void> _loadMoreCommunityDecks(_PublicDeckBucket bucket) async {
    if (bucket.isLoadingMore || !bucket.hasMore) return;
    setState(() => bucket.isLoadingMore = true);
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _loadMorePageSize,
        offset: bucket.topics.length,
        wordType: bucket.wordType,
      );
      final newTopics = List<Topic>.from(result['topics'] as List<dynamic>);
      final totalRaw = result['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : bucket.topics.length);
      if (!mounted) return;
      if (!_isBoundToCurrentUser()) return;
      setState(() {
        bucket.topics = List<Topic>.from(bucket.topics)..addAll(newTopics);
        bucket.total = total;
        bucket.isLoadingMore = false;
      });
      _writeTopicsCache();
      if (newTopics.isNotEmpty) {
        await _loadCardCountsForTopics(newTopics);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => bucket.isLoadingMore = false);
    }
  }

  Future<void> _loadAllCardCounts() async {
    final allTopics = _allTopics;
    if (allTopics.isEmpty) return;
    try {
      final topicUserPairs = topicUserPairsForCounts(
        context,
        allTopics,
        publicDecksUseOwner: true,
      );
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: _languagesToShow(context),
      );

      if (!mounted) return;
      if (!_isBoundToCurrentUser()) return;
      final counts = parseTopicCountsResult(result);
      setState(() {
        _topicCardCounts = counts;
      });
      if (counts.isNotEmpty) {
        TopicDecksBrowserCache.communityCounts = Map<int, int>.from(counts);
      }
    } catch (_) {
      // Keep prior counts on failure.
    }
  }

  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final topicUserPairs = topicUserPairsForCounts(
        context,
        topics,
        publicDecksUseOwner: true,
      );
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: _languagesToShow(context),
      );

      if (!mounted) return;
      if (!_isBoundToCurrentUser()) return;
      final newCounts = parseTopicCountsResult(result);
      if (newCounts.isEmpty) return;
      setState(() {
        _topicCardCounts = Map<int, int>.from(_topicCardCounts)
          ..addAll(newCounts);
      });
      TopicDecksBrowserCache.communityCounts =
          Map<int, int>.from(_topicCardCounts);
    } catch (_) {}
  }

  Future<void> _onTopicTap(Topic topic) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return;
    final syncedTopic = _syncFollowStateForTopic(topic);
    final latestTopic = await TopicService.getTopic(topic.id);
    if (!mounted) return;
    final topicForDrawer = latestTopic ?? syncedTopic;
    showTopicDrawer(
      context: context,
      topic: topicForDrawer,
      currentUser: currentUser,
      onTopicUpdated: _onTopicUpdated,
    );
  }

  Topic _copyWithSubscribed(Topic topic, bool isSubscribed) {
    return Topic(
      id: topic.id,
      name: topic.name,
      description: topic.description,
      icon: topic.icon,
      createdByUserId: topic.createdByUserId,
      createdByUsername: topic.createdByUsername,
      createdByImageUrl: topic.createdByImageUrl,
      createdByUser: topic.createdByUser,
      visibility: topic.visibility,
      wordType: topic.wordType,
      likedCount: topic.likedCount,
      subscribedCount: topic.subscribedCount,
      sharedWithUsersCount: topic.sharedWithUsersCount,
      userLiked: topic.userLiked,
      userSubscribed: isSubscribed,
      userShared: topic.userShared,
      userTopicOwner: topic.userTopicOwner,
      userShareStatus: topic.userShareStatus,
      userIsFirstTopicOwner: topic.userIsFirstTopicOwner,
      createdAt: topic.createdAt,
    );
  }

  Topic _syncFollowStateForTopic(Topic topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id;
    if (currentUserId == null || topic.visibility != 'public') return topic;
    if (topic.createdByUserId == currentUserId ||
        topic.userTopicOwner == true) {
      return topic;
    }
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final followedPublicIds = topicsProvider.topics
        .where((t) => t.visibility == 'public')
        .map((t) => t.id)
        .toSet();
    final isSubscribed = followedPublicIds.contains(topic.id);
    if (topic.userSubscribed == isSubscribed) return topic;
    return _copyWithSubscribed(topic, isSubscribed);
  }

  List<Topic> _syncFollowStateForList(List<Topic> topics) {
    return topics.map(_syncFollowStateForTopic).toList();
  }

  void _onTopicUpdated(Topic updatedTopic) {
    var updated = false;
    for (final bucket in [_sentencesBucket, _wordsBucket]) {
      final index = bucket.topics.indexWhere((t) => t.id == updatedTopic.id);
      if (index == -1) continue;
      setState(() {
        final next = List<Topic>.from(bucket.topics);
        next[index] = updatedTopic;
        bucket.topics = next;
      });
      updated = true;
    }
    if (!updated) return;
    _writeCache();
    widget.onTopicUpdated?.call(updatedTopic);
  }

  Widget _buildBucketCard({
    required _PublicDeckBucket bucket,
    required String header,
    Key? repaintKey,
  }) {
    final syncedTopics = _syncFollowStateForList(bucket.topics);
    return CommunityDecksCard(
      repaintKey: repaintKey,
      header: header,
      hideWhenEmpty: true,
      topics: syncedTopics,
      topicCardCounts: _topicCardCounts,
      onTopicTap: _onTopicTap,
      onTopicUpdated: _onTopicUpdated,
      total: bucket.total,
      hasMore: bucket.hasMore,
      onLoadMore: () => _loadMoreCommunityDecks(bucket),
      isLoadingMore: bucket.isLoadingMore,
    );
  }

  @override
  Widget build(BuildContext context) {
    Provider.of<TopicsProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final bothEmpty =
        _sentencesBucket.topics.isEmpty && _wordsBucket.topics.isEmpty;

    return Padding(
      padding: widget.padding,
      child: _isLoading
          ? const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          : _errorMessage != null
              ? SizedBox(
                  height: 220,
                  child: OfflinePlaceholderCard(
                    title: isOnline
                        ? l10n.topicsErrorLoadingItems
                        : l10n.offlinePlaceholderTitle,
                    message: isOnline
                        ? (_errorMessage ?? '')
                        : l10n.offlineReconnectAndRetry,
                    onRetry: _loadCommunityDecks,
                    retryLabel: l10n.commonRetry,
                  ),
                )
              : bothEmpty
                  ? EmptySectionPlaceholder(
                      message: l10n.topicsNoCommunityDecksAvailable,
                      isOffline: !isOnline,
                      offlineMessage:
                          !isOnline ? l10n.offlineReconnectToContinue : null,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildBucketCard(
                          bucket: _sentencesBucket,
                          header: l10n.topicsPublicDeckSentences,
                          repaintKey:
                              const ValueKey('community_decks_sentences'),
                        ),
                        if (_sentencesBucket.topics.isNotEmpty &&
                            _wordsBucket.topics.isNotEmpty)
                          const SizedBox(height: 12),
                        _buildBucketCard(
                          bucket: _wordsBucket,
                          header: l10n.topicsPublicDeckWords,
                          repaintKey: const ValueKey('community_decks_words'),
                        ),
                      ],
                    ),
    );
  }
}
