import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

class TopicListItem extends StatefulWidget {
  final Topic topic;
  final int? cardCount;
  final bool isLoadingCount;
  final VoidCallback onTap;
  final ValueChanged<Topic> onTopicUpdated;
  /// When true (own topics section): show visibility icon at end of row; show shared count for private topics.
  /// When false (public topics section): hide visibility icon.
  final bool isOwnTopicsSection;
  /// When set, tapping the share count (private topic, own section) opens the share drawer.
  final VoidCallback? onShareCountTap;

  const TopicListItem({
    super.key,
    required this.topic,
    this.cardCount,
    this.isLoadingCount = false,
    required this.onTap,
    required this.onTopicUpdated,
    this.isOwnTopicsSection = false,
    this.onShareCountTap,
  });

  @override
  State<TopicListItem> createState() => _TopicListItemState();
}

class _TopicListItemState extends State<TopicListItem> {
  late Topic _currentTopic;
  bool _isSubscribing = false;

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
  }

  @override
  void didUpdateWidget(TopicListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.id != widget.topic.id ||
        oldWidget.topic.userSubscribed != widget.topic.userSubscribed ||
        oldWidget.topic.subscribedCount != widget.topic.subscribedCount ||
        oldWidget.topic.sharedCount != widget.topic.sharedCount) {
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

  /// Resolve image URL for NetworkImage: full http(s) or baseUrl + path. Returns null for file:// or invalid.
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
    final username = _currentTopic.createdByUsername;
    final imageUrl = _getCreatorImageUrl(_currentTopic.createdByImageUrl);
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

  Widget _buildShareCount(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.share_outlined,
          size: 14,
          color: Theme.of(context)
              .colorScheme
              .onSurface
              .withValues(alpha: 0.6),
        ),
        const SizedBox(width: 4),
        Text(
          _currentTopic.sharedCount.toString(),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
              ),
        ),
      ],
    );
    if (widget.onShareCountTap == null) return row;
    return InkWell(
      onTap: widget.onShareCountTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: row,
      ),
    );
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
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          _toTitleCase(_currentTopic.name),
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (widget.isLoadingCount)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Text(
                          widget.cardCount?.toString() ?? '0',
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
                // Your Topic Islands: show avatar only for topics from another user. Public Topic Islands: always show avatar.
                if (!widget.isOwnTopicsSection || !isOwnTopic) ...[
                  _buildCreatorAvatar(context),
                  const SizedBox(width: 8),
                ],
                // Follower count: subscribed for public, shared for private (own section only for private)
                if (_currentTopic.visibility == 'public') ...[
                  const SizedBox(width: 3),
                  InkWell(
                    onTap: isLoggedIn && !_isSubscribing && !isOwnTopic
                        ? _handleSubscribe
                        : null,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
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
                ] else if (widget.isOwnTopicsSection) ...[
                  // Private topic in own section: show shared count (tappable if onShareCountTap set)
                  const SizedBox(width: 8),
                  _buildShareCount(context),
                ],
                if (widget.isOwnTopicsSection) ...[
                  const SizedBox(width: 8),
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
                ],
              ],
            ),
            if (_currentTopic.description != null &&
                _currentTopic.description!.isNotEmpty) ...[
              Text(
                _currentTopic.description!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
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

