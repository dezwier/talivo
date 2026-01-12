import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/common_widgets/topic_pagination_widget.dart';
import 'topic_list_item.dart';

class TopicSectionCard extends StatefulWidget {
  final String title;
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final bool isLoadingCount;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;
  final VoidCallback? onCreateTopic;

  const TopicSectionCard({
    super.key,
    required this.title,
    required this.topics,
    required this.topicCardCounts,
    required this.isLoadingCount,
    required this.onTopicTap,
    required this.onTopicUpdated,
    this.onCreateTopic,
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

  Widget _buildVerticalTitle(BuildContext context, String title) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
      ),
    );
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16.0, top: 16.0, bottom: 12.0),
            child: SizedBox(
              width: 20,
              child: _buildVerticalTitle(context, widget.title),
            ),
          ),
          Expanded(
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
                      ),
                    ],
                  );
                }).toList(),
                if (paginatedTopics.isNotEmpty) ...[
                  const SizedBox(height: 2),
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
                        if (widget.title == 'created' && widget.onCreateTopic != null)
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
          ),
        ],
      ),
    );
  }
}

