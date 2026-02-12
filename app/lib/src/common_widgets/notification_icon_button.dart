import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';

// Fixed color for top bar - match TopAppBar
const Color _iconColor = Colors.white;

/// Notification icon for the app bar with red badge count.
/// Tap opens a list of completed task notifications; tap on item triggers [onTapItem].
class NotificationIconButton extends StatelessWidget {
  static bool _notificationTapScheduled = false;

  /// Called when user taps a notification item. App should navigate (e.g. open concept drawer, export drawer).
  final void Function(HeavyTaskType type, Map<String, dynamic>? payload) onTapItem;

  const NotificationIconButton({
    super.key,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<TaskNotificationStore>(
      builder: (context, store, _) {
        final unread = store.unreadCount;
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
          onPressed: () => _showNotificationList(context, store),
        );
      },
    );
  }

  void _showNotificationList(BuildContext context, TaskNotificationStore store) {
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
                  child: Consumer<TaskNotificationStore>(
                  builder: (context, store, _) => _NotificationListContent(
                    store: store,
                    onTapItem: (item) {
                      if (_notificationTapScheduled) return;
                      _notificationTapScheduled = true;
                      store.markRead(item.id);
                      remove();
                      final type = item.type;
                      final payload = item.payload;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _notificationTapScheduled = false;
                        onTapItem(type, payload);
                      });
                    },
                    onMarkAllRead: () {
                      store.markAllRead();
                    },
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
  final TaskNotificationStore store;
  final void Function(NotificationItem item) onTapItem;
  final VoidCallback onMarkAllRead;

  const _NotificationListContent({
    required this.store,
    required this.onTapItem,
    required this.onMarkAllRead,
  });

  static const double _listMaxHeight = 320.0;

  @override
  Widget build(BuildContext context) {
    final items = store.items;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No notifications yet',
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
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final phrase = item.payload?['conceptTerm'] as String?;
                final hasPhrase = phrase != null && phrase.isNotEmpty;
                final titleText = (hasPhrase && (item.type == HeavyTaskType.cardCreated || item.type == HeavyTaskType.cardEdited))
                    ? '${item.title}: $phrase'
                    : item.title;
                final timeText = DateFormat.Hm().format(item.createdAt);
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                  leading: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _iconForType(item.type),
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
                    _subtitle(item),
                    style: TextStyle(
                      fontSize: AppTypography.scaleFontSize(12),
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  onTap: () => onTapItem(item),
                );
              },
            ),
          ),
        const SizedBox(height: 12),

      ],
    );
  }

  IconData _iconForType(HeavyTaskType type) {
    switch (type) {
      case HeavyTaskType.cardCreated:
      case HeavyTaskType.cardEdited:
        return Icons.edit_note;
      case HeavyTaskType.generateLemmas:
        return Icons.auto_awesome;
    }
  }

  String _subtitle(NotificationItem item) {
    switch (item.type) {
      case HeavyTaskType.cardCreated:
        return 'Tap to open card';
      case HeavyTaskType.cardEdited:
        return 'Tap to open card';
      case HeavyTaskType.generateLemmas:
        return 'Tap to go to Dictionary';
    }
  }
}
