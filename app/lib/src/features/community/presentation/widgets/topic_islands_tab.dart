import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';

class TopicIslandsTab extends StatefulWidget {
  const TopicIslandsTab({super.key});

  @override
  State<TopicIslandsTab> createState() => _TopicIslandsTabState();
}

class _TopicIslandsTabState extends State<TopicIslandsTab> {
  List<Topic> _topics = [];
  Map<int, int> _topicCardCounts = {}; // topicId -> cardCount
  bool _isLoading = true;
  bool _isLoadingCounts = false;
  String? _errorMessage;
  int _visibleCount = 10; // Number of topics to show initially

  @override
  void initState() {
    super.initState();
    _loadTopics();
  }

  Future<void> _loadTopics() async {
    setState(() {
      _isLoading = true;
      _isLoadingCounts = true;
      _errorMessage = null;
    });

    try {
      // Load all topics and filter to public ones
      final allTopics = await TopicService.getTopics();
      final publicTopics = allTopics
          .where((topic) => topic.visibility == 'public')
          .toList();

      if (mounted) {
        setState(() {
          _topics = publicTopics;
        });
        // Load card counts before showing the list (to avoid re-sorting)
        await _loadAllCardCounts();
        
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error loading topics: ${e.toString()}';
          _isLoading = false;
          _isLoadingCounts = false;
        });
      }
    }
  }

  /// Sort topics by likes (desc), then card count (desc)
  List<Topic> _getSortedTopics(List<Topic> topics) {
    final sorted = List<Topic>.from(topics);
    sorted.sort((a, b) {
      // First sort by likes (descending)
      final likesComparison = b.likedCount.compareTo(a.likedCount);
      if (likesComparison != 0) return likesComparison;
      
      // Then sort by card count (descending)
      final aCount = _topicCardCounts[a.id] ?? 0;
      final bCount = _topicCardCounts[b.id] ?? 0;
      return bCount.compareTo(aCount);
    });
    return sorted;
  }

  Future<void> _loadAllCardCounts() async {
    final publicTopics = _topics.where((topic) => topic.visibility == 'public').toList();
    if (publicTopics.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingCounts = false;
        });
      }
      return;
    }

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.currentUser;
      
      // Use current user's languages if available, otherwise default to English
      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) {
          languagesToShow.add(nativeLang);
        }
        if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }

      // Load counts for visible topics
      final visibleTopics = publicTopics.take(_visibleCount);
      final futures = visibleTopics.map((topic) async {
        try {
          // For public topics, use the topic creator's user_id to see their concepts
          // plus any public concepts in the topic
          final result = await DictionaryQueryService.getDictionary(
            userId: topic.createdByUserId, // Use topic creator's ID to see their concepts + public ones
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

  void _openTopicDrawer(BuildContext context, Topic topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to view topic details'),
        ),
      );
      return;
    }

    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
    );
  }

  void _showMore() {
    setState(() {
      _visibleCount += 10;
    });
    _loadAllCardCounts();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Error loading topics',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _loadTopics,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final publicTopics = _topics.where((topic) => topic.visibility == 'public').toList();
    final sortedTopics = _getSortedTopics(publicTopics);

    if (sortedTopics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.public_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                'No public topics found',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTopics,
      child: ListView(
        padding: const EdgeInsets.all(12.0),
        children: [
          ...sortedTopics.take(_visibleCount).map((topic) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6.0),
              child: _TopicCard(
                topic: topic,
                cardCount: _topicCardCounts[topic.id],
                isLoadingCount: _isLoadingCounts,
                onTap: () => _openTopicDrawer(context, topic),
                onTopicUpdated: (updatedTopic) {
                  setState(() {
                    final index = _topics.indexWhere((t) => t.id == updatedTopic.id);
                    if (index != -1) {
                      _topics[index] = updatedTopic;
                    }
                  });
                },
              ),
            );
          }).toList(),
          if (sortedTopics.length > _visibleCount)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Center(
                child: TextButton(
                  onPressed: _showMore,
                  child: const Text('Show More'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TopicCard extends StatefulWidget {
  final Topic topic;
  final int? cardCount;
  final bool isLoadingCount;
  final VoidCallback onTap;
  final ValueChanged<Topic> onTopicUpdated;

  const _TopicCard({
    required this.topic,
    this.cardCount,
    this.isLoadingCount = false,
    required this.onTap,
    required this.onTopicUpdated,
  });

  @override
  State<_TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<_TopicCard> {
  late Topic _currentTopic;
  bool _isLiking = false;
  bool _isSubscribing = false;

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
  }

  @override
  void didUpdateWidget(_TopicCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.id != widget.topic.id || 
        oldWidget.topic.userLiked != widget.topic.userLiked ||
        oldWidget.topic.userSubscribed != widget.topic.userSubscribed ||
        oldWidget.topic.likedCount != widget.topic.likedCount) {
      _currentTopic = widget.topic;
    }
  }

  Future<void> _handleLike() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to like topics'),
        ),
      );
      return;
    }

    setState(() {
      _isLiking = true;
    });

    try {
      final result = await TopicService.likeTopic(_currentTopic.id);
      if (result['success'] == true && mounted) {
        final updatedTopic = result['topic'] as Topic;
        setState(() {
          _currentTopic = updatedTopic;
        });
        widget.onTopicUpdated(updatedTopic);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] as String? ?? 'Failed to like topic'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLiking = false;
        });
      }
    }
  }

  Future<void> _handleSubscribe() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to subscribe to topics'),
        ),
      );
      return;
    }

    setState(() {
      _isSubscribing = true;
    });

    try {
      final result = await TopicService.subscribeTopic(_currentTopic.id);
      if (result['success'] == true && mounted) {
        final updatedTopic = result['topic'] as Topic;
        setState(() {
          _currentTopic = updatedTopic;
        });
        widget.onTopicUpdated(updatedTopic);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] as String? ?? 'Failed to subscribe to topic'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubscribing = false;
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
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final isLoggedIn = authProvider.currentUser != null;

    return Card(
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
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
                    _currentTopic.icon ?? '📚',
                    style: const TextStyle(fontSize: 20),
                  ),
                  const SizedBox(width: 12),
                  // Title
                  Expanded(
                    child: Text(
                      _toTitleCase(_currentTopic.name),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  // Public icon
                  Icon(
                    Icons.public,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  // Card count
                  if (widget.isLoadingCount)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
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
                          widget.cardCount?.toString() ?? '0',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                              ),
                        ),
                      ],
                    ),
                  // Likes count
                  if (_currentTopic.likedCount > 0) ...[
                    const SizedBox(width: 8),
                    const Text(
                      '❤️',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _currentTopic.likedCount.toString(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                    ),
                  ],
                ],
              ),
              // Description below
              if (_currentTopic.description != null && _currentTopic.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _currentTopic.description!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              // Action buttons (like and subscribe)
              if (isLoggedIn) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    // Like button
                    InkWell(
                      onTap: _isLiking ? null : _handleLike,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _currentTopic.userLiked == true 
                                  ? Icons.favorite 
                                  : Icons.favorite_border,
                              size: 18,
                              color: _currentTopic.userLiked == true
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                            const SizedBox(width: 4),
                            if (_isLiking)
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Subscribe button
                    InkWell(
                      onTap: _isSubscribing ? null : _handleSubscribe,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _currentTopic.userSubscribed == true
                                  ? Icons.notifications
                                  : Icons.notifications_none,
                              size: 18,
                              color: _currentTopic.userSubscribed == true
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                            const SizedBox(width: 4),
                            if (_isSubscribing)
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

