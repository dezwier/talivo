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
  final int? totalItems;
  final bool isSubscribing;
  final String? creatorImageUrl;
  final String? creatorUsername;
  final VoidCallback onSettings;
  final VoidCallback onFollowUnfollow;
  final VoidCallback onExport;
  /// Private topic shared with the current user: remove from deck (minus only).
  final VoidCallback? onRemoveSharedTopic;
  final VoidCallback onCreatorTap;
  final bool hideTitleCount;

  const TopicDrawerHeader({
    super.key,
    required this.topic,
    required this.currentUser,
    required this.totalItems,
    required this.isSubscribing,
    this.creatorImageUrl,
    this.creatorUsername,
    required this.onSettings,
    required this.onFollowUnfollow,
    required this.onExport,
    this.onRemoveSharedTopic,
    required this.onCreatorTap,
    this.hideTitleCount = false,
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
    final canShare = topic.visibility == 'private' &&
        currentUser.isAdmin &&
        topic.createdByUserId == currentUser.id;
    final canOpenSettings = hasFullOwnership || canShare;
    final canOpenMenu = canOpenSettings ||
        canLeaveSharedTopic ||
        isViewerOnlySharedRecipient ||
        (topic.visibility == 'public' && topic.userSubscribed == true);
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.bold,
        );
    final hasCount =
        !hideTitleCount && totalItems != null && totalItems! > 0;
    final hasDescription =
        topic.description != null && topic.description!.trim().isNotEmpty;
    final subtitleParts = <String>[
      if (hasCount) totalItems.toString(),
      if (hasDescription) topic.description!.trim(),
    ];
    final subtitleText = subtitleParts.join(' • ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 12.0, 0.0),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      topic.name,
                      style: titleStyle,
                      softWrap: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildHeaderActionBadge(
                context,
                canOpenMenu: canOpenMenu,
              ),
            ],
          ),
          if (subtitleText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitleText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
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

  Widget _buildHeaderActionBadge(
    BuildContext context, {
    required bool canOpenMenu,
  }) {
    final List<Widget> badgeItems = <Widget>[
      SizedBox(
        width: 32,
        height: 32,
        child: IconButton(
          icon: const Icon(Icons.file_download_outlined, size: 19),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(
            minWidth: 32,
            minHeight: 32,
          ),
          visualDensity: const VisualDensity(
            horizontal: 0,
            vertical: 0,
          ),
          onPressed: onExport,
          tooltip: 'Export Flashcards',
        ),
      ),
      _buildCreatorAvatar(context),
    ];

    // Visibility count: only for public (people + follower count)
    if (topic.visibility == 'public') {
      badgeItems.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
        ),
      );
    }

    if (canOpenMenu || topic.visibility == 'public') {
      badgeItems.add(
        SizedBox(
          width: 32,
          height: 32,
          child: canOpenMenu
              ? IconButton(
                  icon: const Icon(Icons.more_vert, size: 20),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  visualDensity: const VisualDensity(
                    horizontal: 0,
                    vertical: 0,
                  ),
                  onPressed: onSettings,
                  tooltip: AppLocalizations.of(context)!
                      .topicsTopicSettingsTooltip,
                )
              : TopicSubscribeIconButton(
                  compact: true,
                  compactBoxSize: 36,
                  compactIconSize: 24,
                  userSubscribed: topic.userSubscribed == true,
                  isSubscribing: isSubscribing,
                  onPressed: onFollowUnfollow,
                ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color:
            Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: badgeItems,
      ),
    );
  }
}
