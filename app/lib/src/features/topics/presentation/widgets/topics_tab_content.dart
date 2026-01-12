import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/services/topic_update_notifier.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/common_widgets/topic_pagination_widget.dart';

class TopicsTabContent extends StatefulWidget {
  const TopicsTabContent({
    super.key,
  });

  @override
  State<TopicsTabContent> createState() => _TopicsTabContentState();
}

class _TopicsTabContentState extends State<TopicsTabContent>
    with AutomaticKeepAliveClientMixin {
  List<Topic> _allTopics = [];
  List<Topic> _sharedTopics = []; // Topics shared by user
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingCounts = false;
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  bool? _previousLoginState;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _waitForAuthAndLoadTopics();
    // Listen to TopicsProvider changes so both tabs stay in sync
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    topicsProvider.addListener(_onTopicsProviderChanged);
    // Listen to topic update notifications (for follow/unfollow without full reload)
    TopicUpdateNotifier().addListener(_onTopicUpdateNotified);
  }

  void _onTopicsProviderChanged() {
    // When TopicsProvider refreshes (e.g., after creating/deleting a topic), reload topics
    // Don't show loading spinner, just update in place
    // Note: Following/unfollowing topics should NOT trigger this - they use _updateTopicInState directly
    if (mounted && _hasLoadedOnce) {
      _loadTopics(showLoading: false);
    }
  }

  void _onTopicUpdateNotified() {
    // When a topic is updated (e.g., followed/unfollowed), update it in local state
    // without reloading everything
    final notifier = TopicUpdateNotifier();
    final updatedTopic = notifier.updatedTopic;
    if (mounted && updatedTopic != null) {
      _updateTopicInState(updatedTopic, notifyOthers: false);
    }
  }

  Future<void> _waitForAuthAndLoadTopics() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    authProvider.addListener(_onAuthChanged);

    while (authProvider.isInitializing && mounted) {
      await Future.delayed(const Duration(milliseconds: 50));
    }

    if (mounted && authProvider.isLoggedIn) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    _previousLoginState = authProvider.isLoggedIn;

    if (mounted && !_hasLoadedOnce) {
      _hasLoadedOnce = true;
      await _loadTopics();
    }
  }

  void _onAuthChanged() async {
    if (mounted && _hasLoadedOnce) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentLoginState = authProvider.isLoggedIn;

      if (_previousLoginState != currentLoginState) {
        _previousLoginState = currentLoginState;

        if (currentLoginState) {
          await Future.delayed(const Duration(milliseconds: 200));
        }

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
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    topicsProvider.removeListener(_onTopicsProviderChanged);
    TopicUpdateNotifier().removeListener(_onTopicUpdateNotified);
    super.dispose();
  }

  Future<void> _loadTopics({bool showLoading = true}) async {
    setState(() {
      if (showLoading) {
        _isLoading = true;
      }
      _isLoadingCounts = true;
      _errorMessage = null;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final isLoggedIn = authProvider.isLoggedIn;

      if (isLoggedIn) {
        // Load all topics
        final allTopics = await TopicService.getTopics();

        if (mounted) {
          setState(() {
            _allTopics = allTopics;
            _sharedTopics = []; // No longer needed since we removed "shared with others" section
          });
          await _loadAllCardCounts();

          if (mounted) {
            setState(() {
              if (showLoading) {
                _isLoading = false;
              }
            });
          }
        }
      } else {
        // When logged out, only load public topics
        final publicTopics = await TopicService.getTopics();

        if (mounted) {
          setState(() {
            _allTopics = publicTopics;
            _sharedTopics = [];
          });
          await _loadAllCardCounts();

          if (mounted) {
            setState(() {
              if (showLoading) {
                _isLoading = false;
              }
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error loading topics: ${e.toString()}';
          if (showLoading) {
            _isLoading = false;
          }
          _isLoadingCounts = false;
        });
      }
    }
  }

  Future<void> _loadAllCardCounts() async {
    final topicsToLoad = _allTopics.toList();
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

      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) {
          languagesToShow.add(nativeLang);
        }
        if (learningLang != null &&
            learningLang.isNotEmpty &&
            learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }

      final futures = topicsToLoad.map((topic) async {
        try {
          final result = await DictionaryQueryService.getDictionary(
            userId: topic.createdByUserId,
            page: 1,
            pageSize: 1,
            sortBy: 'alphabetical',
            visibleLanguageCodes: languagesToShow,
            includeLemmas: false,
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

  void _updateTopicInState(Topic updatedTopic, {bool notifyOthers = true}) {
    // Only update the topic in the list - this will automatically update categorization
    // without reloading card counts or other sections
    setState(() {
      final index = _allTopics.indexWhere((t) => t.id == updatedTopic.id);
      if (index != -1) {
        // Create a new list to ensure Flutter detects the change
        _allTopics = List<Topic>.from(_allTopics);
        _allTopics[index] = updatedTopic;
      } else {
        // If topic is not in _allTopics yet (shouldn't happen, but just in case), add it
        _allTopics = List<Topic>.from(_allTopics)..add(updatedTopic);
      }
    });
    // Notify other tabs about the update (without triggering full reload)
    if (notifyOthers) {
      TopicUpdateNotifier().notifyTopicUpdated(updatedTopic);
      // Also refresh TopicsProvider to notify dictionary and learn pages
      // Temporarily remove our listener to prevent triggering a full reload in this screen
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      topicsProvider.removeListener(_onTopicsProviderChanged);
      topicsProvider.refresh().then((_) {
        // Re-add listener after refresh completes
        if (mounted) {
          topicsProvider.addListener(_onTopicsProviderChanged);
        }
      });
    }
  }

  void _openCreateTopicDialog(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final userId = authProvider.currentUser?.id;
    
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to create topics'),
        ),
      );
      return;
    }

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
                    titleController.dispose();
                    descriptionController.dispose();
                    iconController.dispose();
                    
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

  List<Topic> _getSortedTopics(List<Topic> topics) {
    final sorted = List<Topic>.from(topics);
    sorted.sort((a, b) {
      final followersComparison =
          b.subscribedCount.compareTo(a.subscribedCount);
      if (followersComparison != 0) return followersComparison;

      final aCount = _topicCardCounts[a.id] ?? 0;
      final bCount = _topicCardCounts[b.id] ?? 0;
      return bCount.compareTo(aCount);
    });
    return sorted;
  }

  Map<String, List<Topic>> _categorizeOwnTopics() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) {
      return {
        'created': <Topic>[],
        'shared': <Topic>[],
      };
    }

    final createdTopics = <Topic>[];
    final sharedTopics = <Topic>[];

    for (final topic in _allTopics) {
      if (topic.createdByUserId == currentUser.id) {
        createdTopics.add(topic);
      }
    }

    // Use the shared topics from API
    sharedTopics.addAll(_sharedTopics);

    return {
      'created': _getSortedTopics(createdTopics),
      'shared': _getSortedTopics(sharedTopics),
    };
  }

  Map<String, List<Topic>> _categorizeCommunityTopics() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final isLoggedIn = authProvider.isLoggedIn;

    if (!isLoggedIn) {
      // When logged out, only show public topics
      final publicTopics = _allTopics
          .where((topic) => topic.visibility == 'public')
          .toList();
      return {
        'public': _getSortedTopics(publicTopics),
        'sharedWithMe': <Topic>[],
        'followed': <Topic>[],
      };
    }

    final publicTopics = <Topic>[];
    final sharedWithMe = <Topic>[];
    final followed = <Topic>[];

    for (final topic in _allTopics) {
      if (topic.visibility == 'public') {
        publicTopics.add(topic);
      }
      if (topic.userShared == true) {
        sharedWithMe.add(topic);
      }
      if (topic.userSubscribed == true) {
        followed.add(topic);
      }
    }

    return {
      'public': _getSortedTopics(publicTopics),
      'sharedWithMe': _getSortedTopics(sharedWithMe),
      'followed': _getSortedTopics(followed),
    };
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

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

    return _buildTopicsView();
  }

  Widget _buildTopicsView() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final isLoggedIn = authProvider.isLoggedIn;
    
    final categorizedOwn = _categorizeOwnTopics();
    final createdTopics = categorizedOwn['created'] ?? <Topic>[];
    
    final categorizedCommunity = _categorizeCommunityTopics();
    final sharedWithMe = categorizedCommunity['sharedWithMe'] ?? <Topic>[];
    final followed = categorizedCommunity['followed'] ?? <Topic>[];
    final publicTopics = categorizedCommunity['public'] ?? <Topic>[];

    return RefreshIndicator(
      onRefresh: _loadTopics,
      child: ListView(
        padding: const EdgeInsets.all(12.0),
        children: [
          // Created section
          if (createdTopics.isNotEmpty)
            _TopicSectionCard(
              title: 'created',
              topics: createdTopics,
              topicCardCounts: _topicCardCounts,
              isLoadingCount: _isLoadingCounts,
              onTopicTap: (topic) => _openTopicDrawer(context, topic),
              onTopicUpdated: _updateTopicInState,
            )
          else
            _EmptySectionPlaceholder(
              title: 'created',
              message: 'Empty',
              onCreateTopic: () => _openCreateTopicDialog(context),
            ),
          // Shared with me section (only when logged in)
          if (isLoggedIn) ...[
            if (sharedWithMe.isNotEmpty)
              _TopicSectionCard(
                title: 'shared',
                topics: sharedWithMe,
                topicCardCounts: _topicCardCounts,
                isLoadingCount: _isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _updateTopicInState,
              )
            else
              _EmptySectionPlaceholder(
                title: 'shared',
                message: 'Empty',
              ),
            // Followed section
            if (followed.isNotEmpty)
              _TopicSectionCard(
                title: 'followed',
                topics: followed,
                topicCardCounts: _topicCardCounts,
                isLoadingCount: _isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _updateTopicInState,
              )
            else
              _EmptySectionPlaceholder(
                title: 'followed',
                message: 'Empty',
              ),
          ],
          // Public section (at the bottom)
          if (publicTopics.isNotEmpty)
            _TopicSectionCard(
              title: 'public',
              topics: publicTopics,
              topicCardCounts: _topicCardCounts,
              isLoadingCount: _isLoadingCounts,
              onTopicTap: (topic) => _openTopicDrawer(context, topic),
              onTopicUpdated: _updateTopicInState,
            )
          else
            _EmptySectionPlaceholder(
              title: 'public',
              message: 'No public topics available',
            ),
        ],
      ),
    );
  }

}

// Reuse the TopicSectionCard from topic_islands_tab.dart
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
  int _currentPage = 1;

  @override
  void didUpdateWidget(_TopicSectionCard oldWidget) {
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
                        if (widget.title == 'created')
                          Builder(
                            builder: (context) {
                              // Get the parent state to access _openCreateTopicDialog
                              final parentState = context.findAncestorStateOfType<_TopicsTabContentState>();
                              return Padding(
                                padding: const EdgeInsets.only(left: 12.0),
                                child: TextButton.icon(
                                  onPressed: parentState != null
                                      ? () => parentState._openCreateTopicDialog(context)
                                      : null,
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Create'),
                                ),
                              );
                            },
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

    if (_currentTopic.createdByUserId == authProvider.currentUser!.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot follow your own topics'),
        ),
      );
      return;
    }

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
    final isOwnTopic =
        currentUser != null && _currentTopic.createdByUserId == currentUser.id;

    return InkWell(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _currentTopic.icon ?? '📚',
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _toTitleCase(_currentTopic.name),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                Icon(
                  _currentTopic.visibility == 'public'
                      ? Icons.public
                      : Icons.lock_outline,
                  size: 16,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                const SizedBox(width: 8),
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
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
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
                if (_currentTopic.visibility == 'public') ...[
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: isLoggedIn && !_isSubscribing && !isOwnTopic
                        ? _handleSubscribe
                        : null,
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
                                ? Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.3)
                                : _currentTopic.userSubscribed == true
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _currentTopic.subscribedCount.toString(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: isOwnTopic
                                      ? Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5)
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
            if (_currentTopic.description != null &&
                _currentTopic.description!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _currentTopic.description!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
                    ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptySectionPlaceholder extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onCreateTopic;

  const _EmptySectionPlaceholder({
    required this.title,
    required this.message,
    this.onCreateTopic,
  });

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
    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16.0, top: 16.0, bottom: 16.0),
            child: SizedBox(
              width: 20,
              child: _buildVerticalTitle(context, title),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '📚',
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          message,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                              ),
                        ),
                      ),
                      Icon(
                        Icons.public,
                        size: 16,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.3),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.collections_bookmark,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.3),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '0',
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
                    ],
                  ),
                ),
                if (onCreateTopic != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 0, 12.0, 0.0),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: onCreateTopic,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Create'),
                      ),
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

