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

part 'notification_icon_button_list.dart';

// Fixed color for top bar - match TopAppBar
const Color _iconColor = Colors.white;

enum _ServerNotificationKind { cardsDue, cardReady, batchReady, trophy, topicShare, friendRequest }

/// Unified entry for merged notification list.
final class _ServerEntry {
  final UserNotificationItem item;
  final _ServerNotificationKind kind;
  _ServerEntry(this.item, this.kind);
  DateTime get createdAt => item.createdAt;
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
