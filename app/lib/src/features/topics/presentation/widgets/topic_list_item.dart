import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart' show LfdAvatar;
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/deck_follow_button.dart';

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

  Widget _buildCreatorAvatar(BuildContext context) {
    return LfdAvatar(
      id: _currentTopic.createdByUser?.avatar,
      seed: _currentTopic.createdByUserId,
      size: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final topicsProvider = Provider.of<TopicsProvider>(context);
    final isOwnTopic = currentUser != null &&
        (_currentTopic.userTopicOwner == true ||
            _currentTopic.createdByUserId == currentUser.id);
    final providerPublicById = <int, Topic>{
      for (final t
          in topicsProvider.topics.where((t) => t.visibility == 'public'))
        t.id: t,
    };
    final isProviderSubscribed =
        providerPublicById[_currentTopic.id]?.userSubscribed == true;
    final followedPublicTopicIds = topicsProvider.topics
        .where((t) => t.visibility == 'public')
        .where((t) => t.userSubscribed == true)
        .map((t) => t.id)
        .toSet();
    final isEffectivelySubscribed = isOwnTopic ||
        isProviderSubscribed ||
        followedPublicTopicIds.contains(_currentTopic.id);
    final showPublicSubscribe = !widget.isOwnTopicsSection &&
        _currentTopic.visibility == 'public' &&
        currentUser != null &&
        !isOwnTopic;

    // A premium pack not followed is locked: a tap opens Premium, not the topic.
    final opensPremium = _currentTopic.locked && !isEffectivelySubscribed;

    return InkWell(
      onTap: opensPremium
          ? () => showPremiumComparisonDrawer(context, source: 'locked_pack', focus: PremiumFocus.ofPack(_currentTopic.packCode))
          : widget.onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16.0,
          showPublicSubscribe ? 4.0 : 9.0,
          showPublicSubscribe ? 12.0 : 16.0,
          showPublicSubscribe ? 4.0 : 10.0,
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildDetails(
                context,
                isEffectivelySubscribed,
                isOwnTopic,
                showFollowers: !showPublicSubscribe,
              ),
            ),
            if (showPublicSubscribe) ...[
              const SizedBox(width: 12),
              DeckFollowButton(
                topic: _currentTopic,
                isFollowing: isEffectivelySubscribed,
                onTopicUpdated: (updated) {
                  setState(() => _currentTopic = updated);
                  widget.onTopicUpdated(updated);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetails(
    BuildContext context,
    bool isEffectivelySubscribed,
    bool isOwnTopic, {
    required bool showFollowers,
  }) {
    return Column(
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
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_currentTopic.locked) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.lock_outline,
                      size: 16,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                      semanticLabel:
                          AppLocalizations.of(context)!.premiumPackLocked,
                    ),
                  ],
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
            // Your Topic Islands: show avatar only for topics from another user. Public section: no avatar (admin-only).
            if (widget.isOwnTopicsSection && !isOwnTopic) ...[
              _buildCreatorAvatar(context),
              const SizedBox(width: 8),
            ],
            // Followers (public only). A row with the follow toggle shows
            // them on the toggle instead.
            if (showFollowers && _currentTopic.visibility == 'public') ...[
              const SizedBox(width: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isEffectivelySubscribed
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
    );
  }
}
