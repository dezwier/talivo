import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/controllers/topics_controller.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';

class TopicsTabContent extends StatefulWidget {
  const TopicsTabContent({
    super.key,
  });

  @override
  State<TopicsTabContent> createState() => _TopicsTabContentState();
}

class _TopicsTabContentState extends State<TopicsTabContent>
    with AutomaticKeepAliveClientMixin {
  late TopicsController _controller;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    _controller = TopicsController(authProvider, topicsProvider);
    _controller.waitForAuthAndLoadTopics();
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _openTopicDrawer(BuildContext context, topic) {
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

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_controller.isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_controller.errorMessage != null) {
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
                _controller.errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => _controller.loadTopics(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return _buildTopicsView();
  }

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

  Widget _buildTopicsView() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final isLoggedIn = authProvider.isLoggedIn;
    
    final categorizedOwn = _controller.categorizeOwnTopics();
    final createdTopics = categorizedOwn['created'] ?? [];
    
    final categorizedCommunity = _controller.categorizeCommunityTopics();
    final sharedWithMe = categorizedCommunity['sharedWithMe'] ?? [];
    final followed = categorizedCommunity['followed'] ?? [];
    final publicTopics = categorizedCommunity['public'] ?? [];

    final hasOwnTopics = createdTopics.isNotEmpty || 
                        (isLoggedIn && sharedWithMe.isNotEmpty) ||
                        (isLoggedIn && followed.isNotEmpty);

    return RefreshIndicator(
      onRefresh: () => _controller.loadTopics(),
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Own Topics section (created + shared + followed)
          if (hasOwnTopics) ...[
            _buildSectionTitle('Own Topics', Icons.folder_outlined),
            // Fineprint for owned topics section
            Padding(
              padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 8.0),
              child: Text(
                'These are your owned topics: created, shared with you, and followed by you. They show up in dictionary and lessons.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
            ),
            // Created section
            if (createdTopics.isNotEmpty)
              TopicSectionCard(
                title: 'created',
                topics: createdTopics,
                topicCardCounts: _controller.topicCardCounts,
                isLoadingCount: _controller.isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _controller.updateTopicInState,
                onCreateTopic: () => showCreateTopicDialog(context),
              )
            else
              EmptySectionPlaceholder(
                title: 'created',
                message: 'Empty',
                onCreateTopic: () => showCreateTopicDialog(context),
              ),
            // Shared with me section (only when logged in and has topics)
            if (isLoggedIn && sharedWithMe.isNotEmpty)
              TopicSectionCard(
                title: 'shared',
                topics: sharedWithMe,
                topicCardCounts: _controller.topicCardCounts,
                isLoadingCount: _controller.isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _controller.updateTopicInState,
              ),
            // Followed section (only when logged in and has topics)
            if (isLoggedIn && followed.isNotEmpty)
              TopicSectionCard(
                title: 'followed',
                topics: followed,
                topicCardCounts: _controller.topicCardCounts,
                isLoadingCount: _controller.isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _controller.updateTopicInState,
              ),
          ],
          // Public Topics section
          if (publicTopics.isNotEmpty || !hasOwnTopics) ...[
            _buildSectionTitle('Public Topics', Icons.public_outlined),
            // Fineprint for public topics section
            Padding(
              padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 8.0),
              child: Text(
                'These are public topics made by the community. You can follow them to add them to your lessons and dictionary.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
            ),
            // Public section (at the bottom)
            if (publicTopics.isNotEmpty)
              TopicSectionCard(
                title: 'public',
                topics: publicTopics,
                topicCardCounts: _controller.topicCardCounts,
                isLoadingCount: _controller.isLoadingCounts,
                onTopicTap: (topic) => _openTopicDrawer(context, topic),
                onTopicUpdated: _controller.updateTopicInState,
              )
            else
              const EmptySectionPlaceholder(
                title: 'public',
                message: 'No public topics available',
              ),
          ],
        ],
      ),
    );
  }
}
