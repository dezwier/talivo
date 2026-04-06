import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_island_remove_confirm_dialog.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_subscribe_icon_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TopicListItem extends StatefulWidget {
  final Topic topic;
  final int? cardCount;
  final VoidCallback onTap;
  final ValueChanged<Topic> onTopicUpdated;

  /// When true (own topics section): show visibility icon at end of row.
  /// When false (public topics section): hide visibility icon.
  final bool isOwnTopicsSection;

  const TopicListItem({
    super.key,
    required this.topic,
    this.cardCount,
    required this.onTap,
    required this.onTopicUpdated,
    this.isOwnTopicsSection = false,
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
        oldWidget.topic.sharedWithUsersCount !=
            widget.topic.sharedWithUsersCount) {
      _currentTopic = widget.topic;
    }
  }

  /// Resolve image URL for NetworkImage: full http(s) or baseUrl + path. Returns null for file:// or invalid.
  String? _getCreatorImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('file://')) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl =
        imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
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

  Future<void> _handleSubscribe() async {
    if (_isSubscribing) return;
    final unsubscribing = _currentTopic.userSubscribed == true;
    if (unsubscribing) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
    }
    setState(() => _isSubscribing = true);
    try {
      final result = await TopicService.subscribeTopic(_currentTopic.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated(updatedTopic);
      } else {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(
          context,
          result['error'] as String? ??
              AppLocalizations.of(context)!.topicsFollowUpdateFailed,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final isOwnTopic = currentUser != null &&
        (_currentTopic.userTopicOwner == true ||
            _currentTopic.createdByUserId == currentUser.id);
    final showPublicSubscribe = !widget.isOwnTopicsSection &&
        _currentTopic.visibility == 'public' &&
        currentUser != null &&
        !isOwnTopic;

    return InkWell(
      onTap: widget.onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16.0,
          12.0,
          showPublicSubscribe ? 6.0 : 16.0,
          12.0,
        ),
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
                          _currentTopic.name,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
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
                // Private topic you own/co-own: share hint — rounded (filled-style) when ≥1 recipient.
                if (widget.isOwnTopicsSection &&
                    isOwnTopic &&
                    _currentTopic.visibility == 'private') ...[
                  const SizedBox(width: 4),
                  Icon(
                    _currentTopic.sharedWithUsersCount > 0
                        ? Icons.share_rounded
                        : Icons.share_outlined,
                    size: 16,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(
                          alpha: _currentTopic.sharedWithUsersCount > 0
                              ? 0.82
                              : 0.42,
                        ),
                  ),
                ],
                // Your Topic Islands: show avatar only for topics from another user. Public section: no avatar (admin-only).
                if (widget.isOwnTopicsSection && !isOwnTopic) ...[
                  _buildCreatorAvatar(context),
                  const SizedBox(width: 8),
                ],
                // Count with visibility icon (people for public only; private has no icon/count)
                if (_currentTopic.visibility == 'public') ...[
                  const SizedBox(width: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        (_currentTopic.userSubscribed == true || isOwnTopic)
                            ? Icons.people
                            : Icons.people_outline,
                        size: 14,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _currentTopic.subscribedCount.toString(),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5)),
                      ),
                    ],
                  ),
                  if (showPublicSubscribe) ...[
                    const SizedBox(width: 4),
                    TopicSubscribeIconButton(
                      compact: false,
                      userSubscribed: _currentTopic.userSubscribed == true,
                      isSubscribing: _isSubscribing,
                      onPressed: _handleSubscribe,
                    ),
                  ],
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
