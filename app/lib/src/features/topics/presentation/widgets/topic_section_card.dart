import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'topic_list_item.dart';

class TopicSectionCard extends StatefulWidget {
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;
  /// When true (Your Topics): show visibility icon at end; show shared count for private.
  /// When false (Public Topic Islands): hide visibility icon in items.
  final bool isOwnTopicsSection;
  /// When set, tapping the share count on private topics opens the share drawer.
  final ValueChanged<Topic>? onShareCountTap;

  const TopicSectionCard({
    super.key,
    required this.topics,
    required this.topicCardCounts,
    required this.onTopicTap,
    required this.onTopicUpdated,
    this.isOwnTopicsSection = false,
    this.onShareCountTap,
  });

  @override
  State<TopicSectionCard> createState() => _TopicSectionCardState();
}

class _TopicSectionCardState extends State<TopicSectionCard> {
  static const int _initialCount = 3;
  bool _showAll = false;

  /// Breakpoint for "show all topics" without expand/collapse (tablets, desktops).
  /// Lower than wideScreenBreakpoint (1024) so tablets in landscape (e.g. 768–900px) get full list.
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
    final showExpandCollapse = !isBigScreen && topics.length > _initialCount;
    final displayedTopics = showExpandCollapse && !_showAll
        ? topics.take(_initialCount).toList()
        : topics;

    return Container(
      margin: const EdgeInsets.only(bottom: 4.0),
      decoration: _cardDecoration(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          ...displayedTopics.asMap().entries.map((entry) {
            final index = entry.key;
            final topic = entry.value;
            return Column(
              children: [
                if (index > 0)
                  Divider(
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
                  onShareCountTap: widget.onShareCountTap != null
                      ? () => widget.onShareCountTap!(topic)
                      : null,
                ),
              ],
            );
          }),
          if (showExpandCollapse)
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 10.0),
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _showAll = !_showAll;
                      });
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
                      child: Text(
                        _showAll ? AppLocalizations.of(context)!.topicsShowLess : AppLocalizations.of(context)!.topicsShowAll,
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

