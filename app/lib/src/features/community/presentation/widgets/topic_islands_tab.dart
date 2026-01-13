import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/common_widgets/topic_pagination_widget.dart';

class TopicIslandsTab extends StatefulWidget {
  const TopicIslandsTab({super.key});

  @override
  State<TopicIslandsTab> createState() => _TopicIslandsTabState();
}

class _TopicIslandsTabState extends State<TopicIslandsTab> with AutomaticKeepAliveClientMixin {
  List<Topic> _topics = [];
  Map<int, int> _topicCardCounts = {}; // topicId -> cardCount
  bool _isLoading = true;
  bool _isLoadingCounts = false;
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  bool? _previousLoginState; // Track previous login state to detect actual login/logout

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
    
    // Store initial login state
    _previousLoginState = authProvider.isLoggedIn;
    
    // Load topics once auth is ready
    if (mounted && !_hasLoadedOnce) {
      _hasLoadedOnce = true;
      await _loadTopics();
    }
  }

  void _onAuthChanged() async {
    // Only reload topics on actual login/logout, not on every auth change
    if (mounted && _hasLoadedOnce) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentLoginState = authProvider.isLoggedIn;
      
      // Only reload if login state actually changed (login or logout)
      if (_previousLoginState != currentLoginState) {
        _previousLoginState = currentLoginState;
        
        // If user just logged in, wait a bit for token to be fully available
        if (currentLoginState) {
          await Future.delayed(const Duration(milliseconds: 200));
        }
        
        // Reload topics to get updated counts and user status
        if (mounted) {
          await _loadTopics();
        }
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
      // Load all topics (public and private shared ones)
      // This will include user-specific like/subscribe status if authenticated
      final allTopics = await TopicService.getTopics();

      if (mounted) {
        setState(() {
          _topics = allTopics;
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
    // Load counts for all topics (public and shared private ones)
    final topicsToLoad = _topics.toList();
    if (topicsToLoad.isEmpty) {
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

      // Load counts for all topics
      final futures = topicsToLoad.map((topic) async {
        try {
          // Use the topic creator's user_id to see their concepts
          // For public topics: shows creator's concepts + public concepts
          // For private topics: shows creator's concepts (if shared with user)
          final result = await DictionaryQueryService.getDictionary(
            userId: topic.createdByUserId, // Use topic creator's ID to see their concepts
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

  /// Categorize topics into three sections
  Map<String, List<Topic>> _categorizeTopics(List<Topic> topics) {
    final followedTopics = <Topic>[];
    final sharedTopics = <Topic>[];
    final publicTopics = <Topic>[];

    for (final topic in topics) {
      // Section 1: Topics the user followed (any visibility)
      if (topic.userSubscribed == true) {
        followedTopics.add(topic);
      }
      
      // Section 2: Topics other users shared (userShared == true, typically private topics)
      if (topic.userShared == true) {
        sharedTopics.add(topic);
      }
      
      // Section 3: All public topics (even if subscribed - show all public ones)
      if (topic.visibility == 'public') {
        publicTopics.add(topic);
      }
    }

    return {
      'followed': _getSortedTopics(followedTopics),
      'shared': _getSortedTopics(sharedTopics),
      'public': _getSortedTopics(publicTopics),
    };
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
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

    final categorized = _categorizeTopics(_topics);
    final followedTopics = categorized['followed']!;
    final sharedTopics = categorized['shared']!;
    final allPublicTopics = categorized['public']!;

    final hasAnyTopics = followedTopics.isNotEmpty || 
                        sharedTopics.isNotEmpty || 
                        allPublicTopics.isNotEmpty;

    final hasOwnTopics = followedTopics.isNotEmpty || sharedTopics.isNotEmpty;

    Widget _buildSectionTitle(String title, IconData icon) {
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

    return RefreshIndicator(
      onRefresh: _loadTopics,
      child: !hasAnyTopics
          ? ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                _EmptyTopicCard(),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // Own Topics section (followed + shared)
                if (hasOwnTopics) ...[
                  _buildSectionTitle('Own Topics', Icons.folder_outlined),
                  // Section: Topics the user followed
                  if (followedTopics.isNotEmpty)
                    _TopicSectionCard(
                      title: 'followed',
                      topics: followedTopics,
                      topicCardCounts: _topicCardCounts,
                      isLoadingCount: _isLoadingCounts,
                      onTopicTap: (topic) => _openTopicDrawer(context, topic),
                      onTopicUpdated: (updatedTopic) async {
                        // Update the specific topic in local state
                        setState(() {
                          final index = _topics.indexWhere((t) => t.id == updatedTopic.id);
                          if (index != -1) {
                            _topics[index] = updatedTopic;
                          }
                        });
                        // Refresh topics provider to notify dictionary and learn pages
                        // This ensures they update their topic lists when topics are followed/unfollowed
                        final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
                        await topicsProvider.refresh();
                      },
                    ),
                  // Section: Topics other users shared
                  if (sharedTopics.isNotEmpty)
                    _TopicSectionCard(
                      title: 'shared',
                      topics: sharedTopics,
                      topicCardCounts: _topicCardCounts,
                      isLoadingCount: _isLoadingCounts,
                      onTopicTap: (topic) => _openTopicDrawer(context, topic),
                      onTopicUpdated: (updatedTopic) async {
                        // Update the specific topic in local state
                        setState(() {
                          final index = _topics.indexWhere((t) => t.id == updatedTopic.id);
                          if (index != -1) {
                            _topics[index] = updatedTopic;
                          }
                        });
                        // Refresh topics provider to notify dictionary and learn pages
                        // This ensures they update their topic lists when topics are followed/unfollowed
                        final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
                        await topicsProvider.refresh();
                      },
                    ),
                ],
                // Public Topics section
                if (allPublicTopics.isNotEmpty) ...[
                  _buildSectionTitle('Public Topics', Icons.public_outlined),
                  _TopicSectionCard(
                    title: 'public',
                    topics: allPublicTopics,
                    topicCardCounts: _topicCardCounts,
                    isLoadingCount: _isLoadingCounts,
                    onTopicTap: (topic) => _openTopicDrawer(context, topic),
                    onTopicUpdated: (updatedTopic) async {
                      // Update the specific topic in local state
                      setState(() {
                        final index = _topics.indexWhere((t) => t.id == updatedTopic.id);
                        if (index != -1) {
                          _topics[index] = updatedTopic;
                        }
                      });
                      // Refresh topics provider to notify dictionary and learn pages
                      // This ensures they update their topic lists when topics are followed/unfollowed
                      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
                      await topicsProvider.refresh();
                    },
                  ),
                ],
              ],
            ),
    );
  }
}

class _TopicSectionCard extends StatefulWidget {
  final String title;
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final bool isLoadingCount;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;

  const _TopicSectionCard({
    required this.title,
    required this.topics,
    required this.topicCardCounts,
    required this.isLoadingCount,
    required this.onTopicTap,
    required this.onTopicUpdated,
  });

  @override
  State<_TopicSectionCard> createState() => _TopicSectionCardState();
}

class _TopicSectionCardState extends State<_TopicSectionCard> {
  int _currentPage = 1; // Current page (1-indexed)

  @override
  void didUpdateWidget(_TopicSectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset to page 1 if topics list changed significantly
    if (oldWidget.topics.length != widget.topics.length) {
      final validatedPage = TopicPaginationHelper.validatePage(_currentPage, widget.topics.length);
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
    final totalPages = TopicPaginationHelper.calculateTotalPages(widget.topics.length);
    if (_currentPage < totalPages) {
      setState(() {
        _currentPage++;
      });
    }
  }

  Widget _buildVerticalTitle(BuildContext context, String title) {
    return RotatedBox(
      quarterTurns: -1, // 90 degrees counter-clockwise for vertical text reading top to bottom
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
    // Calculate pagination using helper
    final paginatedTopics = TopicPaginationHelper.getPaginatedItems(widget.topics, _currentPage);
    
    // Ensure current page is valid
    final validatedPage = TopicPaginationHelper.validatePage(_currentPage, widget.topics.length);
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
          // Vertical title on the left
          Padding(
            padding: const EdgeInsets.only(left: 16.0, top: 16.0, bottom: 16.0),
            child: SizedBox(
              width: 20,
              child: _buildVerticalTitle(context, widget.title),
            ),
          ),
          // Topics list with dividers on the right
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
                      _TopicListItem(
                        topic: topic,
                        cardCount: widget.topicCardCounts[topic.id],
                        isLoadingCount: widget.isLoadingCount,
                        onTap: () => widget.onTopicTap(topic),
                        onTopicUpdated: widget.onTopicUpdated,
                      ),
                    ],
                  );
                }).toList(),
                // Pagination controls
                if (paginatedTopics.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: TopicPaginationWidget(
                      currentPage: _currentPage,
                      totalItems: widget.topics.length,
                      onPrevious: _previousPage,
                      onNext: _nextPage,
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
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Description',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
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

class _TopicListItem extends StatefulWidget {
  final Topic topic;
  final int? cardCount;
  final bool isLoadingCount;
  final VoidCallback onTap;
  final ValueChanged<Topic> onTopicUpdated;

  const _TopicListItem({
    required this.topic,
    this.cardCount,
    this.isLoadingCount = false,
    required this.onTap,
    required this.onTopicUpdated,
  });

  @override
  State<_TopicListItem> createState() => _TopicListItemState();
}

class _TopicListItemState extends State<_TopicListItem> {
  late Topic _currentTopic;
  bool _isSubscribing = false;

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
  }

  @override
  void didUpdateWidget(_TopicListItem oldWidget) {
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

    // Prevent users from following private topics
    if (_currentTopic.visibility == 'private') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot follow private topics'),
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

    return InkWell(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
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
                // Public/Private icon
                Icon(
                  _currentTopic.visibility == 'public'
                      ? Icons.public
                      : Icons.lock_outline,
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
                // Followers count with status (only shown for public topics, clickable if logged in and not own topic)
                if (_currentTopic.visibility == 'public') ...[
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
              ],
            ),
            // Description below
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Description',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _currentTopic.description != null && _currentTopic.description!.isNotEmpty
                  ? _currentTopic.description!
                  : 'No description available.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(
                          alpha: _currentTopic.description != null && _currentTopic.description!.isNotEmpty
                              ? 0.7
                              : 0.5,
                        ),
                  ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

