import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/controllers/topics_controller.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_share_drawer.dart';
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

  void _openShareDrawer(BuildContext context, topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to manage sharing'),
        ),
      );
      return;
    }

    showTopicShareDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: _controller.updateTopicInState,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // Only show full-screen spinner on initial load; keep old content visible during refresh
    if (_controller.isLoading && !_controller.hasLoadedOnce) {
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

  Widget _buildSectionTitle(String title, IconData icon, {Widget? trailing}) {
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
          if (trailing != null) ...[
            const Spacer(),
            trailing,
          ],
        ],
      ),
    );
  }

  Widget _buildTopicsView() {
    final ownTopics = _controller.getMergedOwnTopics();
    final categorizedCommunity = _controller.categorizeCommunityTopics();
    final publicTopics = categorizedCommunity['public'] ?? [];
    final hasOwnTopics = ownTopics.isNotEmpty;

    return RefreshIndicator(
      onRefresh: () => _controller.loadTopics(),
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Own Topics (created + shared with you + followed as one list)
          if (hasOwnTopics) ...[
            _buildSectionTitle(
              'Your Topic Islands',
              Icons.folder_special_outlined,
              trailing: IconButton(
                icon: const Icon(Icons.add, size: 22),
                onPressed: () => showCreateTopicDialog(context),
                tooltip: 'Create topic',
                style: IconButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.all(4),
                ),
              ),
            ),
            TopicSectionCard(
              topics: ownTopics,
              topicCardCounts: _controller.topicCardCounts,
              onTopicTap: (topic) => _openTopicDrawer(context, topic),
              onTopicUpdated: _controller.updateTopicInState,
              isOwnTopicsSection: true,
              onShareCountTap: (topic) => _openShareDrawer(context, topic),
            ),
          ] else ...[
            _buildSectionTitle(
              'Your Topic Islands',
              Icons.folder_special_outlined,
              trailing: IconButton(
                icon: const Icon(Icons.add, size: 22),
                onPressed: () => showCreateTopicDialog(context),
                tooltip: 'Create topic',
                style: IconButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.all(4),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 8.0),
              child: Text(
                'These are your owned topics: created, shared with you, and followed by you. They show up in dictionary and lessons.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
              ),
            ),
            EmptySectionPlaceholder(
              message: 'Empty',
              onCreateTopic: () => showCreateTopicDialog(context),
            ),
          ],
          // Public Topics section
          _buildSectionTitle('Public Topic Islands', Icons.public_outlined),
          if (publicTopics.isNotEmpty)
            TopicSectionCard(
              topics: publicTopics,
              topicCardCounts: _controller.topicCardCounts,
              onTopicTap: (topic) => _openTopicDrawer(context, topic),
              onTopicUpdated: _controller.updateTopicInState,
              isOwnTopicsSection: false,
            )
          else
            const EmptySectionPlaceholder(
              message: 'No public topics available',
            ),
        ],
      ),
    );
  }
}
