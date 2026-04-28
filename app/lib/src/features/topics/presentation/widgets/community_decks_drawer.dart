import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

class CommunityDecksDrawer extends StatefulWidget {
  final ScrollController? scrollController;

  const CommunityDecksDrawer({
    super.key,
    this.scrollController,
  });

  @override
  State<CommunityDecksDrawer> createState() => _CommunityDecksDrawerState();
}

class _CommunityDecksDrawerState extends State<CommunityDecksDrawer> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.topicsCommunityDecks,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: widget.scrollController,
                padding: EdgeInsets.zero,
                children: [
                  const TopicDecksCardSection(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  ),
                  CommunityDecksCardSection(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
  static List<Topic>? _cachedCommunityDecks;
  static int? _cachedCommunityDecksTotal;
  static Map<int, int>? _cachedCommunityDeckCounts;

  List<Topic> _communityDecks = [];
  int _communityDecksTotal = 0;
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (_cachedCommunityDecks != null &&
        _cachedCommunityDecksTotal != null &&
        _cachedCommunityDeckCounts != null) {
      _communityDecks = List<Topic>.from(_cachedCommunityDecks!);
      _communityDecksTotal = _cachedCommunityDecksTotal!;
      _topicCardCounts = Map<int, int>.from(_cachedCommunityDeckCounts!);
      _isLoading = false;
    } else {
      _loadCommunityDecks();
    }
  }

  Future<void> _loadCommunityDecks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _initialPageSize,
        offset: 0,
      );
      final topics = List<Topic>.from(result['topics'] as List<dynamic>);
      final totalRaw = result['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);

      if (!mounted) return;
      setState(() {
        _communityDecks = topics;
        _communityDecksTotal = total;
      });
      _cachedCommunityDecks = List<Topic>.from(topics);
      _cachedCommunityDecksTotal = total;
      await _loadAllCardCounts();
      if (!mounted) return;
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

  Future<void> _loadMoreCommunityDecks() async {
    if (_isLoadingMore || _communityDecks.length >= _communityDecksTotal) return;
    setState(() => _isLoadingMore = true);
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _loadMorePageSize,
        offset: _communityDecks.length,
      );
      final newTopics = List<Topic>.from(result['topics'] as List<dynamic>);
      final totalRaw = result['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : _communityDecks.length);
      if (!mounted) return;
      setState(() {
        _communityDecks = List<Topic>.from(_communityDecks)..addAll(newTopics);
        _communityDecksTotal = total;
        _isLoadingMore = false;
      });
      _cachedCommunityDecks = List<Topic>.from(_communityDecks);
      _cachedCommunityDecksTotal = total;
      if (newTopics.isNotEmpty) {
        await _loadCardCountsForTopics(newTopics);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _loadAllCardCounts() async {
    if (_communityDecks.isEmpty) return;
    try {
      final languagesToShow = _languagesToShow(context);
      final topicUserPairs = _communityDecks
          .map((t) => MapEntry(t.id, t.createdByUserId as int?))
          .toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      final counts = countsMap != null
          ? Map<int, int>.fromEntries(
              countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
            )
          : <int, int>{};
      setState(() {
        _topicCardCounts = counts;
      });
      _cachedCommunityDeckCounts = Map<int, int>.from(counts);
    } catch (_) {
      // Keep prior counts on failure.
    }
  }

  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final languagesToShow = _languagesToShow(context);
      final topicUserPairs =
          topics.map((t) => MapEntry(t.id, t.createdByUserId as int?)).toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      if (countsMap == null) return;
      final newCounts = Map<int, int>.fromEntries(
        countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
      );
      setState(() {
        _topicCardCounts = Map<int, int>.from(_topicCardCounts)
          ..addAll(newCounts);
      });
      _cachedCommunityDeckCounts = Map<int, int>.from(_topicCardCounts);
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
    if (topic.createdByUserId == currentUserId || topic.userTopicOwner == true) {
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
    final index = _communityDecks.indexWhere((t) => t.id == updatedTopic.id);
    if (index == -1) return;
    setState(() {
      final updated = List<Topic>.from(_communityDecks);
      updated[index] = updatedTopic;
      _communityDecks = updated;
    });
    _cachedCommunityDecks = List<Topic>.from(_communityDecks);
    widget.onTopicUpdated?.call(updatedTopic);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when topic subscriptions change elsewhere (e.g. filter sheet).
    Provider.of<TopicsProvider>(context);
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final syncedTopics = _syncFollowStateForList(_communityDecks);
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
                    message:
                        isOnline ? (_errorMessage ?? '') : l10n.offlineReconnectAndRetry,
                    onRetry: _loadCommunityDecks,
                    retryLabel: l10n.commonRetry,
                  ),
                )
              : CommunityDecksCard(
                  topics: syncedTopics,
                  topicCardCounts: _topicCardCounts,
                  onTopicTap: (topic) => _onTopicTap(topic),
                  onTopicUpdated: _onTopicUpdated,
                  total: _communityDecksTotal,
                  hasMore: _communityDecks.length < _communityDecksTotal,
                  onLoadMore: _loadMoreCommunityDecks,
                  isLoadingMore: _isLoadingMore,
                ),
    );
  }
}

class TopicDecksCardSection extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final ValueChanged<Topic>? onTopicUpdated;

  const TopicDecksCardSection({
    super.key,
    this.padding = EdgeInsets.zero,
    this.onTopicUpdated,
  });

  @override
  State<TopicDecksCardSection> createState() => _TopicDecksCardSectionState();
}

class _TopicDecksCardSectionState extends State<TopicDecksCardSection> {
  static const int _initialPageSize = 5;
  static const int _loadMorePageSize = 5;
  static List<Topic>? _cachedTopicDecks;
  static int? _cachedPrivateTopicTotal;
  static int? _cachedPrivateOffset;
  static bool? _cachedHasMorePrivateTopics;
  static Map<int, int>? _cachedTopicDeckCounts;

  List<Topic> _topicDecks = [];
  int _privateTopicTotal = 0;
  int _privateOffset = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMorePrivateTopics = true;
  String? _errorMessage;
  Map<int, int> _topicCardCounts = {};

  @override
  void initState() {
    super.initState();
    if (_cachedTopicDecks != null &&
        _cachedPrivateTopicTotal != null &&
        _cachedPrivateOffset != null &&
        _cachedHasMorePrivateTopics != null &&
        _cachedTopicDeckCounts != null) {
      _topicDecks = List<Topic>.from(_cachedTopicDecks!);
      _privateTopicTotal = _cachedPrivateTopicTotal!;
      _privateOffset = _cachedPrivateOffset!;
      _hasMorePrivateTopics = _cachedHasMorePrivateTopics!;
      _topicCardCounts = Map<int, int>.from(_cachedTopicDeckCounts!);
      _isLoading = false;
    } else {
      _loadTopicDecks();
    }
  }

  Future<void> _loadTopicDecks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _topicDecks = [];
      _privateTopicTotal = 0;
      _privateOffset = 0;
      _hasMorePrivateTopics = true;
    });

    try {
      await _fetchPrivateTopicDecks(limit: _initialPageSize);
      await _loadAllCardCounts();
      if (!mounted) return;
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

  Future<void> _fetchPrivateTopicDecks({required int limit}) async {
    final aggregated = List<Topic>.from(_topicDecks);
    var offset = _privateOffset;
    var hasMore = _hasMorePrivateTopics;
    var total = _privateTopicTotal;
    final seenIds = aggregated.map((t) => t.id).toSet();

    while (hasMore && aggregated.length < limit) {
      // Includes owned and shared topics accessible to the current user.
      final yourIslandsResult = await TopicService.getYourTopicIslandsPage(
        limit: limit,
        offset: offset,
      );
      final pageTopics = List<Topic>.from(
        (yourIslandsResult['topics'] as List<dynamic>),
      );
      final pageTotalRaw = yourIslandsResult['total'];
      total = pageTotalRaw is int
          ? pageTotalRaw
          : (pageTotalRaw is num ? pageTotalRaw.toInt() : total);

      if (pageTopics.isEmpty) {
        hasMore = false;
        break;
      }

      offset += pageTopics.length;
      hasMore = offset < total;
      for (final topic in pageTopics) {
        if (topic.visibility != 'private') continue;
        if (seenIds.add(topic.id)) {
          aggregated.add(topic);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _topicDecks = aggregated;
      _privateOffset = offset;
      _privateTopicTotal = total;
      _hasMorePrivateTopics = hasMore;
    });
    _cachedTopicDecks = List<Topic>.from(_topicDecks);
    _cachedPrivateOffset = _privateOffset;
    _cachedPrivateTopicTotal = _privateTopicTotal;
    _cachedHasMorePrivateTopics = _hasMorePrivateTopics;
  }

  Future<void> _loadMoreTopicDecks() async {
    if (_isLoadingMore || !_hasMorePrivateTopics) return;
    setState(() => _isLoadingMore = true);
    final currentLength = _topicDecks.length;
    try {
      await _fetchPrivateTopicDecks(
        limit: currentLength + _loadMorePageSize,
      );
      final newTopics = _topicDecks.skip(currentLength).toList();
      if (newTopics.isNotEmpty) {
        await _loadCardCountsForTopics(newTopics);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  Future<void> _loadAllCardCounts() async {
    if (_topicDecks.isEmpty) return;
    try {
      final topicUserPairs = _topicDecks
          .map((t) => MapEntry(t.id, t.createdByUserId as int?))
          .toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: _languagesToShow(context),
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      final counts = countsMap != null
          ? Map<int, int>.fromEntries(
              countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
            )
          : <int, int>{};
      setState(() {
        _topicCardCounts = counts;
      });
      _cachedTopicDeckCounts = Map<int, int>.from(counts);
    } catch (_) {}
  }

  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final topicUserPairs =
          topics.map((t) => MapEntry(t.id, t.createdByUserId as int?)).toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: _languagesToShow(context),
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      if (countsMap == null) return;
      final newCounts = Map<int, int>.fromEntries(
        countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
      );
      setState(() {
        _topicCardCounts = Map<int, int>.from(_topicCardCounts)..addAll(newCounts);
      });
      _cachedTopicDeckCounts = Map<int, int>.from(_topicCardCounts);
    } catch (_) {}
  }

  Future<void> _onTopicTap(Topic topic) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return;
    final latestTopic = await TopicService.getTopic(topic.id);
    if (!mounted) return;
    showTopicDrawer(
      context: context,
      topic: latestTopic ?? topic,
      currentUser: currentUser,
      onTopicUpdated: _onTopicUpdated,
    );
  }

  void _onTopicUpdated(Topic updatedTopic) {
    final index = _topicDecks.indexWhere((t) => t.id == updatedTopic.id);
    if (index == -1) return;
    setState(() {
      final updated = List<Topic>.from(_topicDecks);
      updated[index] = updatedTopic;
      _topicDecks = updated;
    });
    _cachedTopicDecks = List<Topic>.from(_topicDecks);
    widget.onTopicUpdated?.call(updatedTopic);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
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
                    message:
                        isOnline ? (_errorMessage ?? '') : l10n.offlineReconnectAndRetry,
                    onRetry: _loadTopicDecks,
                    retryLabel: l10n.commonRetry,
                  ),
                )
              : _topicDecks.isEmpty
                  ? EmptySectionPlaceholder(
                      message: l10n.topicsNoTopicDecksAvailable,
                      isOffline: !isOnline,
                      offlineMessage:
                          !isOnline ? l10n.offlineReconnectToContinue : null,
                    )
                  : TopicSectionCard(
                      topics: _topicDecks,
                      topicCardCounts: _topicCardCounts,
                      onTopicTap: (topic) => _onTopicTap(topic),
                      onTopicUpdated: _onTopicUpdated,
                      isOwnTopicsSection: true,
                      total: _topicDecks.length +
                          (_hasMorePrivateTopics ? 1 : 0),
                      hasMore: _hasMorePrivateTopics,
                      onLoadMore: _loadMoreTopicDecks,
                      isLoadingMore: _isLoadingMore,
                    ),
    );
  }
}

void showCommunityDecksDrawer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => CommunityDecksDrawer(
        scrollController: scrollController,
      ),
    ),
  );
}

List<String> _languagesToShow(BuildContext context) {
  final authProvider = Provider.of<AuthProvider>(context, listen: false);
  final currentUser = authProvider.currentUser;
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
  return languagesToShow;
}
