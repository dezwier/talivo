import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';

/// Store for server-backed user notifications (topic followed, topic shared).
/// Fetch on login and when opening the notification panel; clear on logout.
class UserNotificationStore extends ChangeNotifier {
  final List<UserNotificationItem> _items = [];
  bool _isLoading = false;

  List<UserNotificationItem> get items => List.unmodifiable(_items);
  int get unreadCount => _items.where((e) => !e.read).length;
  bool get isLoading => _isLoading;

  /// Fetch notifications from API. Call when user is logged in (e.g. after login, when opening panel).
  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      final list = await NotificationsService.getNotifications();
      _items.clear();
      _items.addAll(list);
    } catch (_) {
      // keep existing list on error
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Clear notifications (e.g. on logout).
  void clear() {
    _items.clear();
    notifyListeners();
  }

  /// Mark a notification as read (API + local update).
  Future<void> markRead(int id) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final ok = await NotificationsService.markRead(id);
    if (ok) {
      final prev = _items[index];
      _items[index] = UserNotificationItem(
        id: prev.id,
        type: prev.type,
        topicId: prev.topicId,
        topicName: prev.topicName,
        actorUserId: prev.actorUserId,
        actorUsername: prev.actorUsername,
        read: true,
        createdAt: prev.createdAt,
      );
      notifyListeners();
    }
  }
}
