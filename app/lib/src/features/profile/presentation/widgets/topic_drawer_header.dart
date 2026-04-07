import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_subscribe_icon_button.dart';

/// Header section of the topic drawer: handle bar, icon, title, count, creator avatar,
/// visibility + count, share/settings (owner) or follow button (public).
class TopicDrawerHeader extends StatelessWidget {
  final Topic topic;
  final User currentUser;
  final int totalItems;
  final bool isSubscribing;
  final String? creatorImageUrl;
  final String? creatorUsername;
  final VoidCallback onShare;
  final VoidCallback onSettings;
  final VoidCallback onFollowUnfollow;
  /// Private topic shared with the current user: remove from deck (minus only).
  final VoidCallback? onRemoveSharedTopic;
  final VoidCallback onCreatorTap;
  final bool showShareRequestActions;
  final bool shareRequestIsCoOwner;
  final bool isHandlingShareRequest;
  final VoidCallback? onAcceptShareRequest;
  final VoidCallback? onDeclineShareRequest;

  const TopicDrawerHeader({
    super.key,
    required this.topic,
    required this.currentUser,
    required this.totalItems,
    required this.isSubscribing,
    this.creatorImageUrl,
    this.creatorUsername,
    required this.onShare,
    required this.onSettings,
    required this.onFollowUnfollow,
    this.onRemoveSharedTopic,
    required this.onCreatorTap,
    this.showShareRequestActions = false,
    this.shareRequestIsCoOwner = false,
    this.isHandlingShareRequest = false,
    this.onAcceptShareRequest,
    this.onDeclineShareRequest,
  });

  @override
  Widget build(BuildContext context) {
    final isFirstTopicOwner = topic.userIsFirstTopicOwner == true;

    /// Shared as viewer only: show minus like unfollow (no settings).
    final isViewerOnlySharedRecipient = topic.visibility == 'private' &&
        topic.userShareStatus == 'accepted' &&
        onRemoveSharedTopic != null &&
        topic.userTopicOwner != true;

    /// Co-owner or owner who joined via share can leave if not the first owner (matches leave-shared API).
    final canLeaveSharedTopic = topic.visibility == 'private' &&
        topic.userShareStatus == 'accepted' &&
        onRemoveSharedTopic != null &&
        topic.userShared == true &&
        !isFirstTopicOwner;

    final hasFullOwnership = (topic.userTopicOwner == true ||
            topic.createdByUserId == currentUser.id) &&
        !isViewerOnlySharedRecipient &&
        topic.userShareStatus != 'pending';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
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
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        topic.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      totalItems.toString(),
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
              const SizedBox(width: 8),
              _buildCreatorAvatar(context),
              const SizedBox(width: 8),
              // Visibility count: only for public (people + follower count)
              if (topic.visibility == 'public') ...[
                Icon(
                  topic.userSubscribed == true ||
                          topic.userTopicOwner == true ||
                          topic.createdByUserId == currentUser.id
                      ? Icons.people
                      : Icons.people_outline,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                const SizedBox(width: 4),
                Text(
                  topic.subscribedCount.toString(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                      ),
                ),
              ],
              if (hasFullOwnership) ...[
                const SizedBox(width: 12),
                if (topic.visibility == 'private' &&
                    currentUser.isAdmin &&
                    topic.createdByUserId == currentUser.id) ...[
                  IconButton(
                    icon: const Icon(Icons.share, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onShare,
                    tooltip:
                        AppLocalizations.of(context)!.topicsShareTopicTooltip,
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.settings, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onSettings,
                  tooltip:
                      AppLocalizations.of(context)!.topicsTopicSettingsTooltip,
                ),
                if (canLeaveSharedTopic) ...[
                  const SizedBox(width: 8),
                  TopicSubscribeIconButton(
                    compact: false,
                    userSubscribed: true,
                    isSubscribing: isSubscribing,
                    onPressed: onRemoveSharedTopic!,
                  ),
                ],
              ] else if (topic.visibility == 'public') ...[
                const SizedBox(width: 8),
                TopicSubscribeIconButton(
                  compact: false,
                  userSubscribed: topic.userSubscribed == true,
                  isSubscribing: isSubscribing,
                  onPressed: onFollowUnfollow,
                ),
              ] else if (isViewerOnlySharedRecipient) ...[
                const SizedBox(width: 8),
                TopicSubscribeIconButton(
                  compact: false,
                  userSubscribed: true,
                  isSubscribing: isSubscribing,
                  onPressed: onRemoveSharedTopic!,
                ),
              ],
            ],
          ),
          if (topic.description != null && topic.description!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              topic.description!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
                  ),
            ),
          ],
          if (showShareRequestActions) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: isHandlingShareRequest ? null : onAcceptShareRequest,
                    child: const Text('Accept'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: isHandlingShareRequest ? null : onDeclineShareRequest,
                    child: const Text('Decline'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'If you accept, these cards will be added to your cards and be available for learning. '
              'You will also ${shareRequestIsCoOwner ? 'be' : 'not be'} able to add, edit and delete cards, or edit the topic island.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCreatorAvatar(BuildContext context) {
    final avatar = SizedBox(
      width: 20,
      height: 20,
      child: CircleAvatar(
        radius: 10,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage:
            creatorImageUrl != null ? NetworkImage(creatorImageUrl!) : null,
        child: creatorImageUrl != null
            ? null
            : Text(
                creatorUsername != null && creatorUsername!.isNotEmpty
                    ? creatorUsername![0].toUpperCase()
                    : '?',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
      ),
    );
    return GestureDetector(
      onTap: onCreatorTap,
      behavior: HitTestBehavior.opaque,
      child: avatar,
    );
  }
}
