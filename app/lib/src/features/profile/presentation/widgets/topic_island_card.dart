import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';

class TopicIslandCard extends StatelessWidget {
  final List<Topic> topics;
  final User currentUser;
  final bool isLoading;
  final double? horizontalMargin;

  const TopicIslandCard({
    super.key,
    required this.topics,
    required this.currentUser,
    this.isLoading = false,
    this.horizontalMargin,
  });

  /// Filter topics to show only user's topics
  List<Topic> _getUserTopics() {
    return topics.where((topic) => topic.createdByUserId == currentUser.id).toList();
  }

  void _openTopicDrawer(BuildContext context, Topic topic) {
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
    );
  }

  @override
  Widget build(BuildContext context) {
    final userTopics = _getUserTopics();

    if (isLoading) {
      return Container(
        margin: EdgeInsets.symmetric(horizontal: horizontalMargin ?? 16.0),
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (userTopics.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: EdgeInsets.symmetric(horizontal: horizontalMargin ?? 16.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Topics Islands',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                // Calculate columns based on screen width
                final crossAxisCount = constraints.maxWidth > 1024 ? 8 : constraints.maxWidth > 850 ? 6 : constraints.maxWidth > 700 ? 4 : constraints.maxWidth > 400 ? 3 : 2;
                final spacing = 8.0;
                final runSpacing = 8.0;
                final itemWidth = (constraints.maxWidth - (spacing * (crossAxisCount - 1))) / crossAxisCount;

                return Wrap(
                  spacing: spacing,
                  runSpacing: runSpacing,
                  children: userTopics.map((topic) {
                    return SizedBox(
                      width: itemWidth,
                      child: _TopicCard(
                        topic: topic,
                        currentUser: currentUser,
                        onTap: () => _openTopicDrawer(context, topic),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicCard extends StatefulWidget {
  final Topic topic;
  final User currentUser;
  final VoidCallback onTap;

  const _TopicCard({
    required this.topic,
    required this.currentUser,
    required this.onTap,
  });

  @override
  State<_TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<_TopicCard> {
  int? _cardCount;
  bool _isLoadingCount = false;

  @override
  void initState() {
    super.initState();
    _loadCardCount();
  }

  Future<void> _loadCardCount() async {
    setState(() {
      _isLoadingCount = true;
    });

    try {
      // Get native and learning languages
      final nativeLang = widget.currentUser.langNative;
      final learningLang = widget.currentUser.langLearning;
      final languagesToShow = <String>[];
      if (nativeLang.isNotEmpty) {
        languagesToShow.add(nativeLang);
      }
      if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
        languagesToShow.add(learningLang);
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }

      final result = await DictionaryQueryService.getDictionary(
        userId: widget.currentUser.id,
        page: 1,
        pageSize: 1, // We only need the total count
        sortBy: 'alphabetical',
        visibleLanguageCodes: languagesToShow,
        includeLemmas: false, // Topics only apply to phrases
        includePhrases: true,
        topicIds: [widget.topic.id],
        includeWithoutTopic: false,
      );

      if (result['success'] == true && mounted) {
        setState(() {
          _cardCount = result['total'] as int? ?? 0;
          _isLoadingCount = false;
        });
      } else if (mounted) {
        setState(() {
          _cardCount = 0;
          _isLoadingCount = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cardCount = 0;
          _isLoadingCount = false;
        });
      }
    }
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text
        .split(' ')
        .map((word) => word.isEmpty
            ? word
            : word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Topic Icon
              Text(
                widget.topic.icon ?? '📚',
                style: const TextStyle(fontSize: 15),
              ),
              const SizedBox(width: 6),
              // Name (bigger)
              Expanded(
                child: Text(
                  _toTitleCase(widget.topic.name),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              // Public/Private icon (no color)
              Icon(
                widget.topic.visibility == 'public'
                    ? Icons.public
                    : Icons.lock_outline,
                size: 12,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 6),
              // Card count
              if (_isLoadingCount)
                const SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.collections_bookmark,
                      size: 12,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      _cardCount?.toString() ?? '0',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                          ),
                    ),
                  ],
                ),
              // Likes
              if (widget.topic.liked > 0) ...[
                const SizedBox(width: 6),
                const Text(
                  '❤️',
                  style: TextStyle(fontSize: 10),
                ),
                const SizedBox(width: 2),
                Text(
                  widget.topic.liked.toString(),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

