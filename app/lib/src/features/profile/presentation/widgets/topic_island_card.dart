import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/common_widgets/topic_pagination_widget.dart';

class TopicIslandCard extends StatefulWidget {
  final List<Topic> topics;
  final User currentUser;
  final bool isLoading;
  final double? horizontalMargin;
  final bool showCreateButton;
  final bool showOnlyPublicTopics;
  final bool isReadOnly;
  /// When true (e.g. user drawer in community), hide avatar and public/private icon.
  final bool hideAvatarAndVisibilityIcon;
  /// Called when a topic is updated (e.g. follow/unfollow) so parent can refresh.
  final ValueChanged<Topic>? onTopicUpdated;
  /// When set, use show more/show less instead of pagination (e.g. in user profile drawer).
  /// Same pattern as TopicSectionCard: show first [initialVisibleCount] items, then "Show all" / "Show less".
  final int? initialVisibleCount;
  /// When true (e.g. user drawer), topic rows use no horizontal padding so content aligns with dividers.
  final bool compactListPadding;

  const TopicIslandCard({
    super.key,
    required this.topics,
    required this.currentUser,
    this.isLoading = false,
    this.horizontalMargin,
    this.showCreateButton = true,
    this.showOnlyPublicTopics = false,
    this.isReadOnly = false,
    this.hideAvatarAndVisibilityIcon = false,
    this.onTopicUpdated,
    this.initialVisibleCount,
    this.compactListPadding = false,
  });

  @override
  State<TopicIslandCard> createState() => _TopicIslandCardState();
}

class _TopicIslandCardState extends State<TopicIslandCard> {
  Map<int, int> _topicCardCounts = {}; // topicId -> cardCount
  int _currentPage = 1; // Current page (1-indexed), used when not using show more/less
  bool _showAll = false; // Used when initialVisibleCount is set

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
      // Use topic creator's user ID to get the correct count for each topic
      final futures = userTopics.map((topic) async {
        try {
          final result = await DictionaryService.instance.getDictionary(
            userId: topic.createdByUserId, // Use topic creator's ID to see their concepts
            page: 1,
            pageSize: 1, // We only need the total count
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
      final counts = Map<int, int>.fromEntries(results);

      if (mounted) {
        setState(() {
          _topicCardCounts = counts;
        });
      }
    } catch (e) {
      // Keep previous counts on error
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
                    // Reset to first page to show new topic if needed
                    setState(() {
                      _currentPage = 1;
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
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: widget.currentUser,
      onTopicUpdated: widget.onTopicUpdated,
    );
  }

  void _previousPage() {
    if (_currentPage > 1) {
      setState(() {
        _currentPage--;
      });
    }
  }

  void _nextPage() {
    final userTopics = _getUserTopics();
    final sortedTopics = _getSortedTopics(userTopics);
    final totalPages = TopicPaginationHelper.calculateTotalPages(sortedTopics.length);
    
    if (_currentPage < totalPages) {
      setState(() {
        _currentPage++;
      });
    }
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

    final useShowMoreLess = widget.initialVisibleCount != null;
    final initialCount = widget.initialVisibleCount ?? 3;
    final showExpandCollapse = useShowMoreLess && sortedTopics.length > initialCount;
    final displayedTopics = useShowMoreLess
        ? (showExpandCollapse && !_showAll
            ? sortedTopics.take(initialCount).toList()
            : sortedTopics)
        : TopicPaginationHelper.getPaginatedItems(sortedTopics, _currentPage);

    // Ensure current page is valid (only when using pagination)
    if (!useShowMoreLess) {
      final validatedPage = TopicPaginationHelper.validatePage(_currentPage, sortedTopics.length);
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
            if (sortedTopics.isNotEmpty)
              Column(
                children: displayedTopics.asMap().entries.map((entry) {
                  final index = entry.key;
                  final topic = entry.value;
                  return Column(
                    children: [
                      if (index > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 0,
                          endIndent: 0,
                        ),
                      _TopicListItem(
                        topic: topic,
                        currentUser: widget.currentUser,
                        cardCount: _topicCardCounts[topic.id],
                        onTap: () => _openTopicDrawer(context, topic),
                        hideAvatarAndVisibilityIcon: widget.hideAvatarAndVisibilityIcon,
                        compactPadding: widget.compactListPadding,
                      ),
                    ],
                  );
                }).toList(),
              ),
            // Show more/less or Pagination and Create buttons
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (showExpandCollapse)
                  Expanded(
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
                              _showAll ? 'Show less' : 'Show all',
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
                  )
                else if (!useShowMoreLess)
                  TopicPaginationWidget(
                    currentPage: _currentPage,
                    totalItems: sortedTopics.length,
                    onPrevious: _previousPage,
                    onNext: _nextPage,
                  )
                else
                  const SizedBox.shrink(),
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

class _TopicListItem extends StatelessWidget {
  final Topic topic;
  final User currentUser;
  final int? cardCount;
  final VoidCallback onTap;
  final bool hideAvatarAndVisibilityIcon;
  final bool compactPadding;

  const _TopicListItem({
    required this.topic,
    required this.currentUser,
    this.cardCount,
    required this.onTap,
    this.hideAvatarAndVisibilityIcon = false,
    this.compactPadding = false,
  });

  String? _getCreatorImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('file://')) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  Widget _buildCreatorAvatar(BuildContext context) {
    final username = topic.createdByUsername;
    final imageUrl = _getCreatorImageUrl(topic.createdByImageUrl);
    return SizedBox(
      width: 20,
      height: 20,
      child: CircleAvatar(
        radius: 10,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
        child: imageUrl != null
            ? null
            : Text(
                username != null && username.isNotEmpty
                    ? username[0].toUpperCase()
                    : '?',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compactPadding ? 0.0 : 16.0,
          vertical: 12.0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  topic.icon ?? '📚',
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          topic.name,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        cardCount?.toString() ?? '0',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                              ),
                        ),
                    ],
                  ),
                ),
                if (!hideAvatarAndVisibilityIcon) ...[
                  _buildCreatorAvatar(context),
                  const SizedBox(width: 8),
                ],
                if (topic.visibility == 'public') ...[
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
                ] else if (!hideAvatarAndVisibilityIcon) ...[
                  Icon(
                    Icons.share_outlined,
                    size: 14,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    topic.sharedCount.toString(),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                        ),
                  ),
                ],
                if (!hideAvatarAndVisibilityIcon) ...[
                  const SizedBox(width: 8),
                  Icon(
                    topic.visibility == 'public'
                        ? Icons.public
                        : Icons.lock_outline,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ],
              ],
            ),
            // Description below
            if (topic.description != null && topic.description!.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                topic.description!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

