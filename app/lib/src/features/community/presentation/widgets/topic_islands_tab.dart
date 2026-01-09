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
  bool _hasLoadedOnce = false;

  @override
  void initState() {
    super.initState();
    _waitForAuthAndLoadTopics();
  }

  Future<void> _waitForAuthAndLoadTopics() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    
    // Set up listener for auth changes BEFORE loading topics
    // This ensures we catch login/logout events
    authProvider.addListener(_onAuthChanged);
    
    // Wait for auth to finish initializing
    while (authProvider.isInitializing && mounted) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    
    // Small delay to ensure token is fully available
    if (mounted && authProvider.isLoggedIn) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    
    // Load topics once auth is ready
    if (mounted && !_hasLoadedOnce) {
      _hasLoadedOnce = true;
      await _loadTopics();
    }
  }

  void _onAuthChanged() async {
    // Reload topics when auth state changes to get updated user status
    // This is important when user logs in/out to get correct like/subscribe status
    if (mounted && _hasLoadedOnce) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      
      // If user just logged in, wait a bit for token to be fully available
      if (authProvider.isLoggedIn) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
      
      // Reload topics to get updated counts and user status
      if (mounted) {
        await _loadTopics();
      }
    }
  }

  @override
  void dispose() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _loadTopics() async {
    setState(() {
      _isLoading = true;
      _isLoadingCounts = true;
      _errorMessage = null;
    });

    try {
      // Load all topics and filter to public ones
      // This will include user-specific like/subscribe status if authenticated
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

    return RefreshIndicator(
      onRefresh: _loadTopics,
      child: sortedTopics.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(12.0),
              children: [
                _EmptyTopicCard(),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(12.0),
              children: [
                ...sortedTopics.take(_visibleCount).map((topic) {
                  return Padding(
                    key: ValueKey('topic_${topic.id}_${topic.userSubscribed}'),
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

class _EmptyTopicCard extends StatelessWidget {
  const _EmptyTopicCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Topic Icon
                Text(
                  '📚',
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(width: 12),
                // Title
                Expanded(
                  child: Text(
                    'No topics created yet',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                  ),
                ),
                // Public icon
                Icon(
                  Icons.public,
                  size: 16,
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
                // Followers count (0)
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.people_outline,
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
            const SizedBox(height: 8),
            Text(
              'Topics will appear here once they are created by users.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
            ),
          ],
        ),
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
        oldWidget.topic.userSubscribed != widget.topic.userSubscribed ||
        oldWidget.topic.subscribedCount != widget.topic.subscribedCount) {
      _currentTopic = widget.topic;
    }
  }

  Future<void> _handleSubscribe() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to follow topics'),
        ),
      );
      return;
    }

    // Prevent users from following their own topics
    if (_currentTopic.createdByUserId == authProvider.currentUser!.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot follow your own topics'),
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
            content: Text(result['error'] as String? ?? 'Failed to follow topic'),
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
    final currentUser = authProvider.currentUser;
    final isOwnTopic = currentUser != null && _currentTopic.createdByUserId == currentUser.id;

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
                  // Followers count with status (clickable if logged in and not own topic)
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: isLoggedIn && !_isSubscribing && !isOwnTopic ? _handleSubscribe : null,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _currentTopic.userSubscribed == true
                                ? Icons.people
                                : Icons.people_outline,
                            size: 14,
                            color: isOwnTopic
                                ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)
                                : _currentTopic.userSubscribed == true
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _currentTopic.subscribedCount.toString(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: isOwnTopic
                                      ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)
                                      : null,
                                ),
                          ),
                          if (_isSubscribing) ...[
                            const SizedBox(width: 4),
                            const SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(strokeWidth: 1.5),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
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
            ],
          ),
        ),
      ),
    );
  }
}

