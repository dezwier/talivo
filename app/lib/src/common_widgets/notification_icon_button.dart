import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

// Fixed color for top bar - match TopAppBar
const Color _iconColor = Colors.white;

/// Unified entry for merged list (task or server cards_due).
sealed class _MergedEntry {
  DateTime get createdAt;
  bool get read;
}

class _TaskEntry extends _MergedEntry {
  final NotificationItem item;
  _TaskEntry(this.item);
  @override
  DateTime get createdAt => item.createdAt;
  @override
  bool get read => item.read;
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

/// Notification icon for the app bar with red badge count.
/// Tap opens task notifications + server cards_due notifications; tap triggers [onTapItem].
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
    return Consumer2<TaskNotificationStore, UserNotificationStore>(
      builder: (context, taskStore, userStore, _) {
        final unread = userStore.unreadCountForBadge;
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
    await userStore.refresh();
    if (!context.mounted) return;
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
                  child: Consumer2<TaskNotificationStore, UserNotificationStore>(
                    builder: (context, taskStore, userStore, _) => _NotificationListContent(
                      taskStore: taskStore,
                      userStore: userStore,
                      onTapTaskItem: (item) {
                        if (_notificationTapScheduled) return;
                        _notificationTapScheduled = true;
                        taskStore.markRead(item.id);
                        remove();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _notificationTapScheduled = false;
                          onTapItem(item.type, item.payload);
                        });
                      },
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
                      onMarkAllTaskRead: () {
                        taskStore.markAllRead();
                        userStore.markAllRead();
                      },
                    )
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
  final void Function(UserNotificationItem item) onTapCardsDueServer;
  final void Function(UserNotificationItem item) onTapCardReadyServer;
  final void Function(UserNotificationItem item) onTapBatchReadyServer;
  final void Function(UserNotificationItem item) onTapTrophyServer;
  final VoidCallback onMarkAllTaskRead;

  const _NotificationListContent({
    required this.taskStore,
    required this.userStore,
    required this.onTapTaskItem,
    required this.onTapCardsDueServer,
    required this.onTapCardReadyServer,
    required this.onTapBatchReadyServer,
    required this.onTapTrophyServer,
    required this.onMarkAllTaskRead,
  });

  static const double _listMaxHeight = 320.0;

  static List<_MergedEntry> _merge(TaskNotificationStore taskStore, UserNotificationStore userStore) {
    // All in-app notifications (except daily reminder) use server created_at as the
    // displayed time for consistency across web and mobile.
    final list = <_MergedEntry>[
      ...userStore.items.where((e) => e.isCardsDue).map((e) => _ServerCardsDueEntry(e)),
      ...userStore.items.where((e) => e.isCardRelated).map((e) => _ServerCardReadyEntry(e)),
      ...userStore.items.where((e) => e.isBatchReady).map((e) => _ServerBatchReadyEntry(e)),
      ...userStore.items.where((e) => e.isTrophyAwarded).map((e) => _ServerTrophyEntry(e)),
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final merged = _merge(taskStore, userStore);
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
                  onPressed: onMarkAllTaskRead,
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
        if (merged.isEmpty)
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
                  _TaskEntry e => _buildTaskTile(context, e.item, onTapTaskItem),
                  _ServerCardsDueEntry e => _buildCardsDueServerTile(
                        context,
                        e.item,
                        userStore.cardsDueCount >= 10 ? userStore.cardsDueCount : 10,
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

  Widget _buildCardsDueServerTile(
    BuildContext context,
    UserNotificationItem item,
    int count,
    String messageTemplate,
    void Function(UserNotificationItem) onTap,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final titleText = messageTemplate.replaceAll('10', '$count');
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
        : getLanguageDisplayName(context, Language(code: langCode, name: langCode));
    final List<String> parts = [];
    if (categoryLabel != null) parts.add(categoryLabel);
    if (periodLabel != null) parts.add(periodLabel);
    parts.add(langLabel);
    final detail = parts.join(' · ');
    return '$detail. ${l10n.notificationTapToView}';
  }

  static IconData _iconForTaskType(HeavyTaskType type) {
    switch (type) {
      case HeavyTaskType.cardCreated:
      case HeavyTaskType.cardEdited:
        return Icons.edit_note;
      case HeavyTaskType.generateLemmas:
        return Icons.auto_awesome;
      case HeavyTaskType.cardsDue:
        return Icons.school;
      case HeavyTaskType.trophyAwarded:
        return Icons.emoji_events_outlined;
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
      case HeavyTaskType.cardsDue:
        return l10n.notificationTapToGoToLearn;
      case HeavyTaskType.trophyAwarded:
        return l10n.notificationTapToViewTrophy;
    }
  }
}
