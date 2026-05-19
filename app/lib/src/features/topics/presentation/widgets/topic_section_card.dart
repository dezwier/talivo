import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_list_item.dart';

class TopicSectionCard extends StatefulWidget {
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;
  /// When true (Your Topics): show visibility icon at end; show shared count for private.
  /// When false (Public Topic Islands): hide visibility icon in items.
  final bool isOwnTopicsSection;
  /// When set with [onLoadMore], enables server-driven "show more": show button when topics.length < total (or when [hasMore] is true if set).
  final int? total;
  /// When set in server mode, overrides the default hasMore (topics.length < total). Use when displayed list is a subset (e.g. filtered); pass true only when more can be loaded from server.
  final bool? hasMore;
  /// Called when user taps "Show more". Load next page and append to topics.
  final VoidCallback? onLoadMore;
  /// True while loading more (e.g. after onLoadMore); shows loading indicator on button.
  final bool isLoadingMore;
  /// Number of topics to show by default before "Show more" (small screens). Default 3; e.g. 7 for public section when logged out.
  final int? initialVisibleCount;
  /// Optional subtle header rendered at the top inside the card.
  final String? header;

  const TopicSectionCard({
    super.key,
    required this.topics,
    required this.topicCardCounts,
    required this.onTopicTap,
    required this.onTopicUpdated,
    this.isOwnTopicsSection = false,
    this.total,
    this.hasMore,
    this.onLoadMore,
    this.isLoadingMore = false,
    this.initialVisibleCount,
    this.header,
  });

  @override
  State<TopicSectionCard> createState() => _TopicSectionCardState();
}

class _TopicSectionCardState extends State<TopicSectionCard> {
  static const int _defaultInitialCount = 3;
  bool _showAll = false;

  int get _initialCount => widget.initialVisibleCount ?? _defaultInitialCount;

  /// Server-driven pagination: total and onLoadMore are set. Show full list; "Show more" when topics.length < total.
  bool get _useServerShowMore =>
      widget.total != null && widget.onLoadMore != null;

  /// Breakpoint for "show all topics" without expand/collapse (tablets, desktops).
  static const double _showAllBreakpoint = 600.0;

  /// Same card decoration as create screen: border, shadow, 12px radius.
  static BoxDecoration _cardDecoration(BuildContext context) {
    return BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        width: 1.0,
        style: BorderStyle.solid,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final topics = widget.topics;
    final isBigScreen = MediaQuery.sizeOf(context).width >= _showAllBreakpoint;
    final useServerShowMore = _useServerShowMore;
    final total = widget.total ?? 0;
    // Server mode: show full list; "Show more" when topics.length < total. Hide when all shown.
    final effectiveHasMore = useServerShowMore &&
        (widget.hasMore ?? (total > 0 && topics.length < total));
    final hasMore = effectiveHasMore && !widget.isLoadingMore;
    final showMoreButton = useServerShowMore
        ? hasMore
        : (!isBigScreen &&
            topics.length > _initialCount &&
            (hasMore || !_showAll));
    final displayedTopics = useServerShowMore
        ? topics
        : (!isBigScreen && topics.length > _initialCount && !_showAll
            ? topics.take(_initialCount).toList()
            : topics);

    return Container(
      margin: const EdgeInsets.only(bottom: 4.0),
      decoration: _cardDecoration(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.header != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  widget.header!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.6),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ...displayedTopics.asMap().entries.map((entry) {
              final index = entry.key;
              final topic = entry.value;
              return Column(
                children: [
                  if (index > 0)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      indent: 16,
                      endIndent: 16,
                    ),
                  TopicListItem(
                    topic: topic,
                    cardCount: widget.topicCardCounts[topic.id],
                    onTap: () => widget.onTopicTap(topic),
                    onTopicUpdated: widget.onTopicUpdated,
                    isOwnTopicsSection: widget.isOwnTopicsSection,
                  ),
                ],
              );
            }),
            if (showMoreButton)
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 10.0),
                child: Center(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        if (_useServerShowMore && hasMore && widget.onLoadMore != null) {
                          widget.onLoadMore!();
                        } else if (!_useServerShowMore) {
                          if (hasMore && widget.onLoadMore != null) {
                            widget.onLoadMore!();
                          } else {
                            setState(() {
                              _showAll = !_showAll;
                            });
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: hasMore && widget.isLoadingMore
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.7),
                                ),
                              )
                            : Text(
                                hasMore
                                    ? AppLocalizations.of(context)!.topicsShowMore
                                    : (_showAll
                                        ? AppLocalizations.of(context)!.topicsShowLess
                                        : AppLocalizations.of(context)!.topicsShowMore),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

