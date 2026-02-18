import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

class TopicIslandsTab extends StatefulWidget {
  const TopicIslandsTab({super.key});

  @override
  State<TopicIslandsTab> createState() => _TopicIslandsTabState();
}

class _TopicIslandsTabState extends State<TopicIslandsTab> with AutomaticKeepAliveClientMixin {
  static const int _initialPageSize = 3;
  static const int _loadMorePageSize = 5;

  List<Topic> _ownTopics = [];
  int _ownTotal = 0;
  List<Topic> _publicTopics = [];
  int _publicTotal = 0;
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingMoreOwn = false;
  bool _isLoadingMorePublic = false;
  String? _errorMessage;
  bool _hasLoadedOnce = false;
  bool? _previousLoginState;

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
      _errorMessage = null;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final isLoggedIn = authProvider.isLoggedIn;
      final ownFuture = isLoggedIn
          ? TopicService.getYourTopicIslandsPage(limit: _initialPageSize, offset: 0)
          : Future<Map<String, dynamic>>.value({'topics': <Topic>[], 'total': 0});
      final publicFuture = TopicService.getPublicTopicsPage(limit: _initialPageSize, offset: 0);

      final results = await Future.wait<Map<String, dynamic>>([ownFuture, publicFuture]);
      final ownResult = results[0];
      final publicResult = results[1];

      if (mounted) {
        setState(() {
          _ownTopics = List<Topic>.from(ownResult['topics'] as List<dynamic>);
          _ownTotal = ownResult['total'] is int
              ? ownResult['total'] as int
              : (ownResult['total'] is num ? (ownResult['total'] as num).toInt() : _ownTopics.length);
          _publicTopics = List<Topic>.from(publicResult['topics'] as List<dynamic>);
          _publicTotal = publicResult['total'] is int
              ? publicResult['total'] as int
              : (publicResult['total'] is num ? (publicResult['total'] as num).toInt() : _publicTopics.length);
        });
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
        });
      }
    }
  }

  Future<void> _loadMoreOwnTopics() async {
    if (_isLoadingMoreOwn || _ownTopics.length >= _ownTotal) return;
    setState(() {
      _isLoadingMoreOwn = true;
    });
    try {
      final result = await TopicService.getYourTopicIslandsPage(
        limit: _loadMorePageSize,
        offset: _ownTopics.length,
      );
      final newTopics = result['topics'] as List<dynamic>;
      if (mounted) {
        setState(() {
          _ownTopics = List<Topic>.from(_ownTopics)..addAll(newTopics.cast<Topic>());
          _ownTotal = result['total'] is int
              ? result['total'] as int
              : (result['total'] is num ? (result['total'] as num).toInt() : _ownTopics.length);
          _isLoadingMoreOwn = false;
        });
        if (newTopics.isNotEmpty) {
          await _loadCardCountsForTopics(newTopics.cast<Topic>().toList());
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMoreOwn = false;
        });
      }
    }
  }

  Future<void> _loadMorePublicTopics() async {
    if (_isLoadingMorePublic || _publicTopics.length >= _publicTotal) return;
    setState(() {
      _isLoadingMorePublic = true;
    });
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _loadMorePageSize,
        offset: _publicTopics.length,
      );
      final newTopics = result['topics'] as List<dynamic>;
      if (mounted) {
        setState(() {
          _publicTopics = List<Topic>.from(_publicTopics)..addAll(newTopics.cast<Topic>());
          _publicTotal = result['total'] is int
              ? result['total'] as int
              : (result['total'] is num ? (result['total'] as num).toInt() : _publicTopics.length);
          _isLoadingMorePublic = false;
        });
        if (newTopics.isNotEmpty) {
          await _loadCardCountsForTopics(newTopics.cast<Topic>().toList());
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMorePublic = false;
        });
      }
    }
  }

  Future<void> _loadAllCardCounts() async {
    final topicsToLoad = <Topic>[..._ownTopics, ..._publicTopics];
    if (topicsToLoad.isEmpty) return;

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

  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.currentUser;
      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) languagesToShow.add(nativeLang);
        if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) languagesToShow.add('en');
      final futures = topics.map((topic) async {
        try {
          final result = await DictionaryService.instance.getDictionary(
            userId: topic.createdByUserId,
            page: 1,
            pageSize: 1,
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
          _topicCardCounts = Map<int, int>.from(_topicCardCounts)..addEntries(counts.entries);
        });
      }
    } catch (_) {}
  }

  void _openTopicDrawer(BuildContext context, Topic topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) {
      AppSnackbar.showError(context, 'Please log in to view topic details');
      return;
    }

    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: _onTopicUpdated,
    );
  }

  void _onTopicUpdated(Topic updatedTopic) async {
    setState(() {
      final ownIndex = _ownTopics.indexWhere((t) => t.id == updatedTopic.id);
      if (ownIndex != -1) {
        _ownTopics = List<Topic>.from(_ownTopics);
        _ownTopics[ownIndex] = updatedTopic;
      } else {
        final publicIndex = _publicTopics.indexWhere((t) => t.id == updatedTopic.id);
        if (publicIndex != -1) {
          _publicTopics = List<Topic>.from(_publicTopics);
          _publicTopics[publicIndex] = updatedTopic;
        }
      }
    });
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    await topicsProvider.refresh();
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

    // Use API order (no client sort) so first 3 and "next 5" stay stable when loading more
    final ownTopics = List<Topic>.from(_ownTopics);
    final allPublicTopics = List<Topic>.from(_publicTopics);
    final hasAnyTopics = ownTopics.isNotEmpty || allPublicTopics.isNotEmpty;

    Widget _buildSectionTitle(String title, IconData icon, {int? totalCount}) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0.0, 8.0, 0.0, 12.0),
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
            if (totalCount != null) ...[
              const SizedBox(width: 4),
              Text(
                '($totalCount)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTopics,
      child: !hasAnyTopics
          ? ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
              children: [
                _EmptyTopicCard(),
              ],
            )
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
              children: [
                if (ownTopics.isNotEmpty) ...[
                  _buildSectionTitle('Your Topic Islands', Icons.folder_special_outlined, totalCount: _ownTotal),
                  TopicSectionCard(
                    topics: ownTopics,
                    topicCardCounts: _topicCardCounts,
                    onTopicTap: (topic) => _openTopicDrawer(context, topic),
                    onTopicUpdated: _onTopicUpdated,
                    isOwnTopicsSection: true,
                    total: _ownTotal,
                    onLoadMore: _loadMoreOwnTopics,
                    isLoadingMore: _isLoadingMoreOwn,
                  ),
                ],
                if (allPublicTopics.isNotEmpty) ...[
                  _buildSectionTitle('Public Topic Islands', Icons.public_outlined, totalCount: _publicTotal),
                  TopicSectionCard(
                    topics: allPublicTopics,
                    topicCardCounts: _topicCardCounts,
                    onTopicTap: (topic) => _openTopicDrawer(context, topic),
                    onTopicUpdated: _onTopicUpdated,
                    isOwnTopicsSection: false,
                    total: _publicTotal,
                    onLoadMore: _loadMorePublicTopics,
                    isLoadingMore: _isLoadingMorePublic,
                  ),
                ],
              ],
            ),
    );
  }
}

/// Same card decoration as create screen: border, shadow, 12px radius.
BoxDecoration _topicIslandCardDecoration(BuildContext context) {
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

class _EmptyTopicCard extends StatelessWidget {
  const _EmptyTopicCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12.0),
      decoration: _topicIslandCardDecoration(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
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
    ),
    );
  }
}
