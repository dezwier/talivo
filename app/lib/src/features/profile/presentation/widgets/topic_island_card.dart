import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';

class TopicIslandCard extends StatefulWidget {
  final List<Topic> topics;
  final User currentUser;
  final bool isLoading;
  final double? horizontalMargin;
  final bool showCreateButton;
  final bool showOnlyPublicTopics;
  final bool isReadOnly;

  const TopicIslandCard({
    super.key,
    required this.topics,
    required this.currentUser,
    this.isLoading = false,
    this.horizontalMargin,
    this.showCreateButton = true,
    this.showOnlyPublicTopics = false,
    this.isReadOnly = false,
  });

  @override
  State<TopicIslandCard> createState() => _TopicIslandCardState();
}

class _TopicIslandCardState extends State<TopicIslandCard> {
  Map<int, int> _topicCardCounts = {}; // topicId -> cardCount
  bool _isLoadingCounts = false;
  int _visibleCount = 3; // Number of topics to show initially

  @override
  void initState() {
    super.initState();
    _loadAllCardCounts();
  }

  @override
  void didUpdateWidget(TopicIslandCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reload counts if topics changed or visible count changed
    if (oldWidget.topics != widget.topics) {
      _loadAllCardCounts();
    }
  }

  /// Filter topics based on widget configuration
  List<Topic> _getUserTopics() {
    if (widget.showOnlyPublicTopics) {
      // Show only public topics
      return widget.topics.where((topic) => topic.visibility == 'public').toList();
    } else {
      // Show only user's topics (default behavior)
      return widget.topics.where((topic) => topic.createdByUserId == widget.currentUser.id).toList();
    }
  }

  /// Sort topics by followers (desc), then card count (desc)
  List<Topic> _getSortedTopics(List<Topic> topics) {
    final sorted = List<Topic>.from(topics);
    sorted.sort((a, b) {
      // First sort by followers (descending)
      final followersComparison = b.subscribedCount.compareTo(a.subscribedCount);
      if (followersComparison != 0) return followersComparison;
      
      // Then sort by card count (descending)
      final aCount = _topicCardCounts[a.id] ?? 0;
      final bCount = _topicCardCounts[b.id] ?? 0;
      return bCount.compareTo(aCount);
    });
    return sorted;
  }

  Future<void> _loadAllCardCounts() async {
    final userTopics = _getUserTopics();
    if (userTopics.isEmpty) return;

    setState(() {
      _isLoadingCounts = true;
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

      // Load counts for ALL topics first (needed for sorting)
      final futures = userTopics.map((topic) async {
        try {
          final result = await DictionaryQueryService.getDictionary(
            userId: widget.currentUser.id,
            page: 1,
            pageSize: 1, // We only need the total count
            sortBy: 'alphabetical',
            visibleLanguageCodes: languagesToShow,
            includeLemmas: false, // Topics only apply to phrases
            includePhrases: true,
            topicIds: [topic.id],
            includeWithoutTopic: false,
          );

          if (result['success'] == true) {
            return MapEntry(topic.id, result['total'] as int? ?? 0);
          }
          return MapEntry(topic.id, 0);
        } catch (e) {
          return MapEntry(topic.id, 0);
        }
      });

      final results = await Future.wait(futures);
      final counts = Map<int, int>.fromEntries(results);

      if (mounted) {
        setState(() {
          _topicCardCounts = counts;
          _isLoadingCounts = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingCounts = false;
        });
      }
    }
  }

  void _openCreateTopicDialog(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final userId = authProvider.currentUser?.id;
    
    if (userId == null) return;

    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    final iconController = TextEditingController();
    String? visibility = 'private';
    bool isCreating = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Topic Island'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title field
                TextField(
                  controller: titleController,
                  enabled: !isCreating,
                  decoration: InputDecoration(
                    labelText: 'Title',
                    hintText: 'Enter topic title',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                // Icon field
                TextField(
                  controller: iconController,
                  enabled: !isCreating,
                  decoration: InputDecoration(
                    labelText: 'Icon',
                    hintText: 'Enter a single emoji',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
                const SizedBox(height: 12),
                // Description field
                TextField(
                  controller: descriptionController,
                  enabled: !isCreating,
                  decoration: InputDecoration(
                    labelText: 'Description (optional)',
                    hintText: 'Enter topic description',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: 4,
                ),
                const SizedBox(height: 12),
                // Visibility selector
                DropdownButtonFormField<String>(
                  value: visibility,
                  decoration: InputDecoration(
                    labelText: 'Visibility',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'private',
                      child: Text('Private'),
                    ),
                    DropdownMenuItem(
                      value: 'public',
                      child: Text('Public'),
                    ),
                  ],
                  onChanged: isCreating ? null : (value) {
                    setDialogState(() {
                      visibility = value;
                    });
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isCreating ? null : () {
                Navigator.of(dialogContext).pop();
                titleController.dispose();
                descriptionController.dispose();
                iconController.dispose();
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isCreating ? null : () async {
                final title = titleController.text.trim();
                if (title.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a title'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }

                setDialogState(() {
                  isCreating = true;
                });

                final result = await TopicService.createTopic(
                  title,
                  userId: userId,
                  description: descriptionController.text.trim().isNotEmpty
                      ? descriptionController.text.trim()
                      : null,
                  icon: iconController.text.trim().isNotEmpty
                      ? iconController.text.trim()
                      : null,
                  visibility: visibility,
                );

                setDialogState(() {
                  isCreating = false;
                });

                if (result['success'] == true) {
                  // Refresh topics provider to get the new topic
                  await topicsProvider.refresh();
                  
                  if (mounted) {
                    Navigator.of(dialogContext).pop();
                    // Reset visible count to show new topic if needed
                    setState(() {
                      _visibleCount = 3;
                    });
                    // Reload card counts for all topics
                    _loadAllCardCounts();
                    
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Topic created successfully!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } else {
                  final errorMessage = result['error'] as String? ?? 'Failed to create topic';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(errorMessage),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
                
                titleController.dispose();
                descriptionController.dispose();
                iconController.dispose();
              },
              child: isCreating
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _openTopicDrawer(BuildContext context, Topic topic) {
    // Show topic drawer from bottom
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: widget.currentUser,
    );
  }

  void _showMore() {
    setState(() {
      _visibleCount += 3;
    });
    // Load counts for newly visible topics
    _loadAllCardCounts();
  }

  void _collapse() {
    setState(() {
      _visibleCount = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final userTopics = _getUserTopics();
    final sortedTopics = _getSortedTopics(userTopics);

    if (widget.isLoading) {
      return Container(
        margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin ?? 16.0),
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

    return Container(
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin ?? 16.0),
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
            Column(
              children: sortedTopics.isEmpty
                  ? [
                      _EmptyTopicCard(),
                    ]
                  : sortedTopics.take(_visibleCount).map((topic) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: _TopicCard(
                          topic: topic,
                          currentUser: widget.currentUser,
                          cardCount: _topicCardCounts[topic.id],
                          isLoadingCount: _isLoadingCounts,
                          onTap: () => _openTopicDrawer(context, topic),
                        ),
                      );
                    }).toList(),
            ),
            // Show More/Collapse and Create buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sortedTopics.length > _visibleCount)
                      TextButton(
                        onPressed: _showMore,
                        child: const Text('Show More'),
                      ),
                    if (_visibleCount > 3)
                      TextButton(
                        onPressed: _collapse,
                        child: const Text('Collapse'),
                      ),
                  ],
                ),
                if (widget.showCreateButton && !widget.isReadOnly)
                  TextButton.icon(
                    onPressed: () => _openCreateTopicDialog(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Create'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicCard extends StatelessWidget {
  final Topic topic;
  final User currentUser;
  final int? cardCount;
  final bool isLoadingCount;
  final VoidCallback onTap;

  const _TopicCard({
    required this.topic,
    required this.currentUser,
    this.cardCount,
    this.isLoadingCount = false,
    required this.onTap,
  });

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
      onTap: onTap,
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
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon and title inline
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Topic Icon
                  Text(
                    topic.icon ?? '📚',
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(width: 5),
                  // Title
                  Expanded(
                    child: Text(
                      _toTitleCase(topic.name),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  // Public/Private icon
                  Icon(
                    topic.visibility == 'public'
                        ? Icons.public
                        : Icons.lock_outline,
                    size: 14,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  // Card count
                  if (isLoadingCount)
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.collections_bookmark,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          cardCount?.toString() ?? '0',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                              ),
                        ),
                      ],
                    ),
                  // Followers
                  if (topic.subscribedCount > 0) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.people_outline,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      topic.subscribedCount.toString(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                    ),
                  ],
                ],
              ),
              // Description below both (icon and title), aligned to the left
              if (topic.description != null && topic.description!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  topic.description!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyTopicCard extends StatelessWidget {
  const _EmptyTopicCard();

  @override
  Widget build(BuildContext context) {
    return InkWell(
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
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon and title inline
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Topic Icon
                  Text(
                    '📚',
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(width: 5),
                  // Title
                  Expanded(
                    child: Text(
                      'No topics created yet',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                    ),
                  ),
                  // Public icon (disabled)
                  Icon(
                    Icons.public,
                    size: 14,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  ),
                  const SizedBox(width: 8),
                  // Card count (0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.collections_bookmark,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '0',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
              // Description below
              const SizedBox(height: 2),
              Text(
                'Create your first topic island to organize your learning content.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

