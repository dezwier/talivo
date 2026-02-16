import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';

// Fixed color for top bar - match TopAppBar
const Color _iconColor = Colors.white;

/// Unified entry for merged notification list (task or user notification).
sealed class _MergedNotification {
  DateTime get createdAt;
  bool get read;
}

class _TaskNotificationEntry extends _MergedNotification {
  final NotificationItem item;
  _TaskNotificationEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

class _UserNotificationEntry extends _MergedNotification {
  final UserNotificationItem item;
  _UserNotificationEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
}

/// Notification icon for the app bar with red badge count.
/// Tap opens a list of task + user notifications; tap on item triggers [onTapItem] or [onTapUserNotification].
class NotificationIconButton extends StatelessWidget {
  static bool _notificationTapScheduled = false;

  /// Called when user taps a task notification. App should navigate (e.g. open concept drawer).
  final void Function(HeavyTaskType type, Map<String, dynamic>? payload) onTapItem;

  /// Called when user taps a user notification (topic followed/shared). App should open the topic drawer.
  final void Function(UserNotificationItem item)? onTapUserNotification;

  const NotificationIconButton({
    super.key,
    required this.onTapItem,
    this.onTapUserNotification,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer2<TaskNotificationStore, UserNotificationStore>(
      builder: (context, taskStore, userStore, _) {
        final unread = taskStore.unreadCount + userStore.unreadCount;
        return IconButton(
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(
              unread > 99 ? '99+' : '$unread',
              style: const TextStyle(fontSize: 10, color: Colors.white),
            ),
            backgroundColor: Colors.red,
            child: const Icon(Icons.notifications_outlined, color: _iconColor),
          ),
          onPressed: () => _showNotificationList(context, taskStore, userStore),
        );
      },
    );
  }

  void _showNotificationList(
    BuildContext context,
    TaskNotificationStore taskStore,
    UserNotificationStore userStore,
  ) async {
    // Refresh user notifications when opening panel (so user sees them after login)
    await userStore.refresh();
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
                  child: Consumer2<TaskNotificationStore, UserNotificationStore>(
                    builder: (context, taskStore, userStore, _) => _NotificationListContent(
                      taskStore: taskStore,
                      userStore: userStore,
                      onTapTaskItem: (item) {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        taskStore.markRead(item.id);
                        remove();
                        final type = item.type;
                        final payload = item.payload;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(type, payload);
                        });
                      },
                      onTapUserItem: onTapUserNotification == null
                          ? null
                          : (item) {
                              if (_notificationTapScheduled) return;
                              _notificationTapScheduled = true;
                              userStore.markRead(item.id);
                              remove();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                _notificationTapScheduled = false;
                                onTapUserNotification!(item);
                              });
                            },
                      onMarkAllTaskRead: () => taskStore.markAllRead(),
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
  final TaskNotificationStore taskStore;
  final UserNotificationStore userStore;
  final void Function(NotificationItem item) onTapTaskItem;
  final void Function(UserNotificationItem item)? onTapUserItem;
  final VoidCallback onMarkAllTaskRead;

  const _NotificationListContent({
    required this.taskStore,
    required this.userStore,
    required this.onTapTaskItem,
    this.onTapUserItem,
    required this.onMarkAllTaskRead,
  });

  static const double _listMaxHeight = 320.0;

  static List<_MergedNotification> _mergeAndSort(
    TaskNotificationStore taskStore,
    UserNotificationStore userStore,
  ) {
    final list = <_MergedNotification>[
      ...taskStore.items.map((e) => _TaskNotificationEntry(e)),
      ...userStore.items.map((e) => _UserNotificationEntry(e)),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final merged = _mergeAndSort(taskStore, userStore);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        if (merged.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              AppLocalizations.of(context)!.notificationNoNotificationsYet,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: AppTypography.scaleFontSize(14),
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _listMaxHeight),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: merged.length,
              itemBuilder: (context, index) {
                final entry = merged[index];
                return switch (entry) {
                  _TaskNotificationEntry e => _buildTaskTile(context, e.item, onTapTaskItem),
                  _UserNotificationEntry e => _buildUserTile(context, e.item, onTapUserItem),
                };
              },
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildTaskTile(
    BuildContext context,
    NotificationItem item,
    void Function(NotificationItem) onTap,
  ) {
    final phrase = item.payload?['conceptTerm'] as String?;
    final hasPhrase = phrase != null && phrase.isNotEmpty;
    final titleText = (hasPhrase && (item.type == HeavyTaskType.cardCreated || item.type == HeavyTaskType.cardEdited))
        ? '${item.title}: $phrase'
        : item.title;
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _iconForTaskType(item.type),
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
        _taskSubtitle(context, item),
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: () => onTap(item),
    );
  }

  Widget _buildUserTile(
    BuildContext context,
    UserNotificationItem item,
    void Function(UserNotificationItem item)? onTap,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final titleText = item.type == 'topic_followed'
        ? l10n.notificationFollowedTopic(item.actorUsername, item.topicName)
        : l10n.notificationSharedTopic(item.actorUsername, item.topicName);
    final timeText = DateFormat.Hm().format(item.createdAt.toLocal());
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      leading: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            item.type == 'topic_followed' ? Icons.people : Icons.share,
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
        AppLocalizations.of(context)!.notificationTapToOpenTopic,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(12),
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      onTap: onTap != null ? () => onTap(item) : null,
    );
  }

  static IconData _iconForTaskType(HeavyTaskType type) {
    switch (type) {
      case HeavyTaskType.cardCreated:
      case HeavyTaskType.cardEdited:
        return Icons.edit_note;
      case HeavyTaskType.generateLemmas:
        return Icons.auto_awesome;
    }
  }

  static String _taskSubtitle(BuildContext context, NotificationItem item) {
    final l10n = AppLocalizations.of(context)!;
    switch (item.type) {
      case HeavyTaskType.cardCreated:
        return l10n.notificationTapToOpenCard;
      case HeavyTaskType.cardEdited:
        return l10n.notificationTapToOpenCard;
      case HeavyTaskType.generateLemmas:
        return l10n.notificationTapToGoToDictionary;
    }
  }
}
