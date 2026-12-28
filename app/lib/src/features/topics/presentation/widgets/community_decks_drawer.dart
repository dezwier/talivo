import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_dictionary_user_id.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_decks_browser_cache.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

part 'community_decks_public_section.dart';

class CommunityDecksDrawer extends StatefulWidget {
  /// The subject it was opened from: it lists that kind of deck only.
  final CardKind kind;
  final ScrollController? scrollController;

  const CommunityDecksDrawer({
    super.key,
    required this.kind,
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
      color: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.navTopicIslands,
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
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          ),
          Expanded(
            child: ListView(
              controller: widget.scrollController,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                TopicDecksBrowser(kind: widget.kind),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared Topic Decks browser: private/shared decks, then community decks.
/// Used by the community Topic Decks tab and the create-screen Manage drawer.
class TopicDecksBrowser extends StatelessWidget {
  /// The kind of deck listed; null: both, where the browser belongs to no subject.
  final CardKind? kind;

  const TopicDecksBrowser({super.key, this.kind});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopicDecksSectionHeader(
          title: l10n.topicsPrivateSharedDecks,
          icon: Icons.style_outlined,
        ),
        const SizedBox(height: 4),
        TopicDecksCardSection(kind: kind),
        const SizedBox(height: 16),
        _TopicDecksSectionHeader(
          title: l10n.topicsCommunityDecks,
          icon: Icons.public,
        ),
        const SizedBox(height: 4),
        CommunityDecksCardSection(kind: kind),
      ],
    );
  }
}

class _TopicDecksSectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _TopicDecksSectionHeader({
    required this.title,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 16.0, 0.0, 12.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class TopicDecksCardSection extends StatefulWidget {
  final CardKind? kind;
  final EdgeInsetsGeometry padding;
  final ValueChanged<Topic>? onTopicUpdated;

  const TopicDecksCardSection({
    super.key,
    required this.kind,
    this.padding = EdgeInsets.zero,
    this.onTopicUpdated,
  });

  @override
  State<TopicDecksCardSection> createState() => _TopicDecksCardSectionState();
}

class _TopicDecksCardSectionState extends State<TopicDecksCardSection> {
  static const int _initialPageSize = 5;
  static const int _loadMorePageSize = 5;

  List<Topic> _topicDecks = [];
  int _privateTopicTotal = 0;
  int _privateOffset = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMorePrivateTopics = true;
  String? _errorMessage;
  Map<int, int> _topicCardCounts = {};
  AuthProvider? _authProvider;
  int? _boundUserId;
  bool _didBindUser = false;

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
    final cached = TopicDecksBrowserCache.privateFor(userId, widget.kind);
    if (cached != null) {
      _topicDecks = List<Topic>.from(cached.decks);
      _privateTopicTotal = cached.total;
      _privateOffset = cached.offset;
      _hasMorePrivateTopics = cached.hasMore;
      _topicCardCounts = Map<int, int>.from(TopicDecksBrowserCache.privateCounts);
      _isLoading = false;
      if (mounted) setState(() {});
      if (!topicCountsCoverTopics(_topicCardCounts, _topicDecks)) {
        _loadAllCardCounts();
      }
    } else {
      _loadTopicDecks();
    }
  }

  @override
  void dispose() {
    _authProvider?.removeListener(_onAuthChanged);
    super.dispose();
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
        kind: widget.kind,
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
    if (!_isBoundToCurrentUser()) return;
    setState(() {
      _topicDecks = aggregated;
      _privateOffset = offset;
      _privateTopicTotal = total;
      _hasMorePrivateTopics = hasMore;
    });
    _writePrivateListCache();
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
      final topicUserPairs = topicUserPairsForCounts(
        context,
        _topicDecks,
        publicDecksUseOwner: false,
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
      TopicDecksBrowserCache.privateCounts.addAll(counts);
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
        publicDecksUseOwner: false,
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
      TopicDecksBrowserCache.privateCounts.addAll(newCounts);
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
      if (widget.kind == null || updatedTopic.kind == widget.kind) {
        updated[index] = updatedTopic;
      } else {
        // Moved to the other subject: it left this list, here and in the API's pages.
        updated.removeAt(index);
        _privateTopicTotal--;
        _privateOffset--;
      }
      _topicDecks = updated;
    });
    _writePrivateListCache();
    widget.onTopicUpdated?.call(updatedTopic);
  }

  bool _isBoundToCurrentUser() {
    return _authProvider?.currentUser?.id == _boundUserId;
  }

  void _writePrivateListCache() {
    if (!_isBoundToCurrentUser()) return;
    TopicDecksBrowserCache.writePrivate(_boundUserId, widget.kind, (
      decks: List<Topic>.from(_topicDecks),
      total: _privateTopicTotal,
      offset: _privateOffset,
      hasMore: _hasMorePrivateTopics,
    ));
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
                    message: isOnline
                        ? (_errorMessage ?? '')
                        : l10n.offlineReconnectAndRetry,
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
                      total:
                          _topicDecks.length + (_hasMorePrivateTopics ? 1 : 0),
                      hasMore: _hasMorePrivateTopics,
                      onLoadMore: _loadMoreTopicDecks,
                      isLoadingMore: _isLoadingMore,
                    ),
    );
  }
}

void showCommunityDecksDrawer(BuildContext context, {required CardKind kind}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => CommunityDecksDrawer(
        kind: kind,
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

/// Matches filter-sheet topic counts for private decks; uses topic owner for
/// public community decks so deck size is visible before subscribe.
List<MapEntry<int, int?>> topicUserPairsForCounts(
  BuildContext context,
  List<Topic> topics, {
  required bool publicDecksUseOwner,
}) {
  final currentUserId =
      Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
  if (!publicDecksUseOwner) {
    return topicUserPairsForDictionaryCounts(topics, currentUserId);
  }
  return topics
      .map(
        (topic) => MapEntry(
          topic.id,
          topic.visibility == 'public' && topic.createdByUserId > 0
              ? topic.createdByUserId
              : userIdForTopicDictionary(topic, currentUserId),
        ),
      )
      .toList();
}

Map<int, int> parseTopicCountsResult(Map<String, dynamic>? result) {
  final rawCounts = result?['counts'];
  if (rawCounts is! Map) return {};
  return Map<int, int>.fromEntries(
    rawCounts.entries.map(
      (entry) => MapEntry(
        int.parse(entry.key.toString()),
        entry.value is int
            ? entry.value as int
            : (entry.value is num ? (entry.value as num).toInt() : 0),
      ),
    ),
  );
}

bool topicCountsCoverTopics(Map<int, int> counts, List<Topic> topics) {
  if (topics.isEmpty) return true;
  if (counts.isEmpty) return false;
  return topics.every((topic) => counts.containsKey(topic.id));
}
