import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/common_widgets/topic_pagination_widget.dart';
import 'topic_list_item.dart';

class TopicSectionCard extends StatefulWidget {
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final bool isLoadingCount;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;
  final VoidCallback? onCreateTopic;
  /// When true (Your Topics): show visibility icon at end; show shared count for private.
  /// When false (Public Topic Islands): hide visibility icon in items.
  final bool isOwnTopicsSection;
  /// When set, tapping the share count on private topics opens the share drawer.
  final ValueChanged<Topic>? onShareCountTap;

  const TopicSectionCard({
    super.key,
    required this.topics,
    required this.topicCardCounts,
    required this.isLoadingCount,
    required this.onTopicTap,
    required this.onTopicUpdated,
    this.onCreateTopic,
    this.isOwnTopicsSection = false,
    this.onShareCountTap,
  });

  @override
  State<TopicSectionCard> createState() => _TopicSectionCardState();
}

class _TopicSectionCardState extends State<TopicSectionCard> {
  int _currentPage = 1;

  @override
  void didUpdateWidget(TopicSectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topics.length != widget.topics.length) {
      final validatedPage =
          TopicPaginationHelper.validatePage(_currentPage, widget.topics.length);
      if (validatedPage != _currentPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _currentPage = validatedPage;
            });
          }
        });
      }
    }
  }

  void _previousPage() {
    if (_currentPage > 1) {
      setState(() {
        _currentPage--;
      });
    }
  }

  void _nextPage() {
    final totalPages =
        TopicPaginationHelper.calculateTotalPages(widget.topics.length);
    if (_currentPage < totalPages) {
      setState(() {
        _currentPage++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final paginatedTopics =
        TopicPaginationHelper.getPaginatedItems(widget.topics, _currentPage);

    final validatedPage =
        TopicPaginationHelper.validatePage(_currentPage, widget.topics.length);
    if (validatedPage != _currentPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _currentPage = validatedPage;
          });
        }
      });
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...paginatedTopics.asMap().entries.map((entry) {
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
                  isLoadingCount: widget.isLoadingCount,
                  onTap: () => widget.onTopicTap(topic),
                  onTopicUpdated: widget.onTopicUpdated,
                  isOwnTopicsSection: widget.isOwnTopicsSection,
                  onShareCountTap: widget.onShareCountTap != null
                      ? () => widget.onShareCountTap!(topic)
                      : null,
                ),
              ],
            );
          }).toList(),
          if (paginatedTopics.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 0, 12.0, 8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: TopicPaginationWidget(
                      currentPage: _currentPage,
                      totalItems: widget.topics.length,
                      onPrevious: _previousPage,
                      onNext: _nextPage,
                    ),
                  ),
                  if (widget.onCreateTopic != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 12.0),
                      child: TextButton.icon(
                        onPressed: widget.onCreateTopic,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Create'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

