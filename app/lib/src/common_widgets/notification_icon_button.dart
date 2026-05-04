import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

// Fixed color for top bar - match TopAppBar
const Color _iconColor = Colors.white;

/// Unified entry for merged list (server notifications only).
sealed class _MergedEntry {
  DateTime get createdAt;
  bool get read;
}

class _ServerCardsDueEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerCardsDueEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _ServerCardReadyEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerCardReadyEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _ServerBatchReadyEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerBatchReadyEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _ServerTrophyEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerTrophyEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _ServerTopicShareEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerTopicShareEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _ServerFriendRequestEntry extends _MergedEntry {
  final UserNotificationItem item;
  _ServerFriendRequestEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

/// Notification icon for the app bar with red badge count.
/// Tap opens server notifications; tap triggers [onTapItem].
class NotificationIconButton extends StatelessWidget {
  static bool _notificationTapScheduled = false;

  /// Called when user taps a notification. App should navigate (e.g. open concept drawer or Learn tab).
  final void Function(HeavyTaskType type, Map<String, dynamic>? payload) onTapItem;

  const NotificationIconButton({
    super.key,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<UserNotificationStore>(
      builder: (context, userStore, _) {
        final unread = userStore.unreadCountForBadge;
        return IconButton(
          visualDensity: VisualDensity.compact,
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(
              unread > 99 ? '99+' : '$unread',
              style: const TextStyle(fontSize: 10, color: Colors.white),
            ),
            backgroundColor: Colors.red,
            child: const Icon(Icons.notifications_outlined, color: _iconColor),
          ),
          onPressed: () => _showNotificationList(context, userStore),
        );
      },
    );
  }

  void _showNotificationList(
    BuildContext context,
    UserNotificationStore userStore,
  ) {
    final uid = Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
    userStore.refreshInBackground(authenticatedUserId: uid);
    userStore.markCurrentAsSeenForBadge();
    if (!context.mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final position = box.localToGlobal(Offset.zero);
    final size = box.size;
    final media = MediaQuery.sizeOf(context);
    const padding = 8.0;
    const maxHeight = 400.0;
    final top = position.dy + size.height + 4;
    final left = (position.dx + size.width / 2 - 160.0).clamp(padding, media.width - 320 - padding);

    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    void remove() {
      entry.remove();
    }
    entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: remove,
          ),
          Positioned(
            left: left,
            top: top,
            width: 320,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (media.height - top - padding).clamp(200.0, maxHeight),
                  ),
                  child: Consumer<UserNotificationStore>(
                    builder: (context, userStore, _) => _NotificationListContent(
                      userStore: userStore,
                      onTapCardsDueServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(HeavyTaskType.cardsDue, null);
                        });
                      },
                      onTapCardReadyServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(HeavyTaskType.cardCreated, {'conceptId': item.conceptId});
                        });
                      },
                      onTapBatchReadyServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(HeavyTaskType.generateLemmas, null);
                        });
                      },
                      onTapTrophyServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(HeavyTaskType.trophyAwarded, {'trophyId': item.trophyId});
                        });
                      },
                      onTapTopicShareServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(HeavyTaskType.topicShare, {
                            'topicId': item.topicId,
                            'topicName': item.topicName,
                            'actorUserId': item.actorUserId,
                            'actorUsername': item.actorUsername,
                          });
                        });
                      },
                      onTapFriendRequestServer: (item) async {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        await userStore.markRead(item.id);
                        if (!context.mounted) return;
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(
                            HeavyTaskType.friendRequest,
                            {
                              'actorUserId': item.actorUserId,
                              'showActions': item.type == 'friend_request_received',
                            },
                          );
                        });
                      },
                      onMarkAllRead: () => userStore.markAllRead(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(entry);
  }
}

class _NotificationListContent extends StatelessWidget {
  final UserNotificationStore userStore;
  final void Function(UserNotificationItem item) onTapCardsDueServer;
  final void Function(UserNotificationItem item) onTapCardReadyServer;
  final void Function(UserNotificationItem item) onTapBatchReadyServer;
  final void Function(UserNotificationItem item) onTapTrophyServer;
  final void Function(UserNotificationItem item) onTapTopicShareServer;
  final void Function(UserNotificationItem item) onTapFriendRequestServer;
  final VoidCallback onMarkAllRead;

  const _NotificationListContent({
    required this.userStore,
    required this.onTapCardsDueServer,
    required this.onTapCardReadyServer,
    required this.onTapBatchReadyServer,
    required this.onTapTrophyServer,
    required this.onTapTopicShareServer,
    required this.onTapFriendRequestServer,
    required this.onMarkAllRead,
  });

  static const double _listMaxHeight = 320.0;

  static List<_MergedEntry> _merge(UserNotificationStore userStore) {
    // All in-app notifications (except daily reminder) use server created_at as the
    // displayed time for consistency across web and mobile.
    final list = <_MergedEntry>[
      ...userStore.items.where((e) => e.isCardsDue).map((e) => _ServerCardsDueEntry(e)),
      ...userStore.items.where((e) => e.isCardRelated).map((e) => _ServerCardReadyEntry(e)),
      ...userStore.items.where((e) => e.isBatchReady).map((e) => _ServerBatchReadyEntry(e)),
      ...userStore.items.where((e) => e.isTrophyAwarded).map((e) => _ServerTrophyEntry(e)),
      ...userStore.items.where((e) => e.isTopicShareRelated).map((e) => _ServerTopicShareEntry(e)),
      ...userStore.items.where((e) => e.isFriendRequestRelated).map((e) => _ServerFriendRequestEntry(e)),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final merged = _merge(userStore);
    final l10n = AppLocalizations.of(context)!;
    final hasUnread = merged.any((e) => !e.read);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        if (merged.isNotEmpty && hasUnread)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 8, bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onMarkAllRead,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.8),
                  ),
                  child: Text(
                    l10n.notificationMarkAllAsRead,
                    style: TextStyle(
                      fontSize: AppTypography.scaleFontSize(12),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (merged.isEmpty && userStore.isRefreshingInBackground)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          )
        else if (merged.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.notificationNoNotificationsYet,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: AppTypography.scaleFontSize(14),
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listMaxHeight),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: merged.length,
              separatorBuilder: (context, index) => Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outline.withOpacity(0.15),
                indent: 56,
                endIndent: 16,
              ),
              itemBuilder: (context, index) {
                final entry = merged[index];
                return switch (entry) {
                  _ServerCardsDueEntry e => _buildCardsDueServerTile(
                        context,
                        e.item,
                        l10n.settingsNotificationsCardsDueMessage,
                        onTapCardsDueServer,
                      ),
                  _ServerCardReadyEntry e => _buildCardReadyServerTile(
                        context,
                        e.item,
                        onTapCardReadyServer,
                        l10n,
                      ),
                  _ServerBatchReadyEntry e => _buildBatchReadyServerTile(
                        context,
                        e.item,
                        onTapBatchReadyServer,
                        l10n,
                      ),
                  _ServerTrophyEntry e => _buildTrophyServerTile(
                        context,
                        e.item,
                        onTapTrophyServer,
                        l10n,
                      ),
                  _ServerTopicShareEntry e => _buildTopicShareServerTile(
                        context,
                        e.item,
                        onTapTopicShareServer,
                        l10n,
                      ),
                  _ServerFriendRequestEntry e => _buildFriendRequestServerTile(
                        context,
                        e.item,
                        onTapFriendRequestServer,
                      ),
                };
              },
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildCardsDueServerTile(
    BuildContext context,
    UserNotificationItem item,
    String titleText,
    void Function(UserNotificationItem) onTap,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.school,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        titleText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: Text(
        l10n.notificationTapToGoToLearn,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }

  Widget _buildCardReadyServerTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem) onTap,
    AppLocalizations l10n,
  ) {
    final label = item.isCardEdit ? l10n.notificationCardUpdated : l10n.notificationCardReady;
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.edit_note,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: item.conceptTerm.isNotEmpty
          ? Text(
              item.conceptTerm,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppTypography.scaleFontSize(12),
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          : null,
      onTap: () => onTap(item),
    );
  }

  Widget _buildBatchReadyServerTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem) onTap,
    AppLocalizations l10n,
  ) {
    final count = item.batchCount ?? 0;
    final subtitleText = count == 1
        ? l10n.notificationBatchOneCardUpdated
        : (count > 0 ? l10n.notificationBatchCardsUpdated(count) : l10n.notificationBatchReady);
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.auto_awesome,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        l10n.notificationNewLanguagesGenerated,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: Text(
        subtitleText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }

  Widget _buildTrophyServerTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem) onTap,
    AppLocalizations l10n,
  ) {
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    final String titleText = _trophyNotificationTitle(l10n);
    final String subtitleText = _trophyNotificationSubtitle(context, item, l10n);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.emoji_events_outlined,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        titleText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: Text(
        subtitleText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }

  /// Title for trophy notification: "You earned a trophy!"
  static String _trophyNotificationTitle(AppLocalizations l10n) {
    return l10n.notificationTrophyEarned;
  }

  /// Subtitle: "Category · period · language. Tap to view"
  static String _trophyNotificationSubtitle(
    BuildContext context,
    UserNotificationItem item,
    AppLocalizations l10n,
  ) {
    final cat = item.trophyCategory;
    final categoryLabel = cat == null || cat.isEmpty
        ? null
        : switch (cat) {
            'write' => l10n.leaderboardLeaderboardCreated,
            'learn' => l10n.leaderboardLeaderboardLearning,
            'graduate' => l10n.leaderboardLeaderboardGraduated,
            _ => cat,
          };
    final period = item.trophyPeriodType;
    final periodLabel = period == null || period.isEmpty
        ? null
        : switch (period) {
            'week' => l10n.notificationTrophyPeriodWeek,
            'month' => l10n.notificationTrophyPeriodMonth,
            'year' => l10n.notificationTrophyPeriodYear,
            _ => period,
          };
    final langCode = item.trophyLanguageCode;
    final langLabel = (langCode == null || langCode.isEmpty)
        ? l10n.notificationTrophyAllLanguages
        : getLanguageDisplayName(
            context,
            Language(
              code: langCode,
              name: langCode,
              hasGender: false,
              hasMultipleArticles: false,
            ),
          );
    final List<String> parts = [];
    if (categoryLabel != null) parts.add(categoryLabel);
    if (periodLabel != null) parts.add(periodLabel);
    parts.add(langLabel);
    final detail = parts.join(' · ');
    return '$detail. ${l10n.notificationTapToView}';
  }

  Widget _buildTopicShareServerTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem) onTap,
    AppLocalizations l10n,
  ) {
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    String topicShareTitle(String base) {
      if (item.actorUsername.isEmpty) return base;
      return '$base · ${item.actorUsername}';
    }

    final title = switch (item.type) {
      'topic_share_request_received' => l10n.notificationTopicShareRequestReceivedTitle(
          item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
        ),
      'topic_share_request_accepted' => l10n.notificationTopicShareRequestAcceptedTitle(
          item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
        ),
      'topic_share_request_declined' => l10n.notificationTopicShareRequestDeclinedTitle(
          item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
        ),
      'topic_share_request_cancelled' =>
        item.title.isNotEmpty
            ? item.title
            : l10n.notificationTopicShareAccessRemovedTitle(
                item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
              ),
      'topic_share_request_role_co_owner' => l10n.notificationTopicShareMadeCoOwnerTitle(
          item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
        ),
      'topic_share_request_role_viewer' => l10n.notificationTopicShareMadeViewerTitle(
          item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone',
        ),
      _ => topicShareTitle('Sharing updated'),
    };
    final subtitle = switch (item.type) {
      'topic_share_request_received' =>
        // Small print should be ONLY the topic island name (no fallback text).
        item.topicName,
      'topic_share_request_accepted' ||
      'topic_share_request_declined' ||
      'topic_share_request_cancelled' ||
      'topic_share_request_role_co_owner' ||
      'topic_share_request_role_viewer' =>
        item.topicName.isNotEmpty ? item.topicName : 'Tap to open topic',
      _ => item.topicName.isNotEmpty ? item.topicName : 'Tap to open topic',
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.share_outlined,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }

  Widget _buildFriendRequestServerTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem) onTap,
  ) {
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    final actor = item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_add_alt_1_outlined,
            color: item.read
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(11),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      title: Text(
        item.type == 'friend_request_accepted'
            ? '$actor accepted your friend request'
            : '$actor sent you a friend request',
        style: TextStyle(
          fontWeight: item.read ? FontWeight.normal : FontWeight.w600,
          fontSize: AppTypography.scaleFontSize(15),
        ),
      ),
      subtitle: Text(
        item.type == 'friend_request_accepted' ? 'Tap to open profile' : 'Tap to review',
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }
}
