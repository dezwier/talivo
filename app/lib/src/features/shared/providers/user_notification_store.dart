import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';

/// Store for server-backed user notifications (topic followed, topic shared, cards_due, card_ready).
/// Holds live cards_due_count from API so the bell can show "cards due" when >= 10.
/// Fetch on login and when opening the notification panel; clear on logout.
class UserNotificationStore extends ChangeNotifier {
  final List<UserNotificationItem> _items = [];
  int _cardsDueCount = 0;
  bool _isLoading = false;
  bool _liveCardsDueBadgeDismissed = false;

  List<UserNotificationItem> get items => List.unmodifiable(_items);
  int get cardsDueCount => _cardsDueCount;
  bool get liveCardsDueBadgeDismissed => _liveCardsDueBadgeDismissed;
  int get unreadCount => _items.where((e) => !e.read).length;
  bool get isLoading => _isLoading;

  /// Call when user opens the notification panel so the "cards due" badge (when count >= 10) is cleared.
  void dismissCardsDueBadge() {
    if (!_liveCardsDueBadgeDismissed) {
      _liveCardsDueBadgeDismissed = true;
      notifyListeners();
    }
  }

  /// Fetch notifications from API. Call when user is logged in (e.g. after login, when opening panel).
  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      final result = await NotificationsService.getNotifications();
      _items.clear();
      _items.addAll(result.items);
      _cardsDueCount = result.cardsDueCount;
      if (_cardsDueCount < 10) _liveCardsDueBadgeDismissed = false;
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
    _cardsDueCount = 0;
    _liveCardsDueBadgeDismissed = false;
    notifyListeners();
  }

  /// Mark a notification as read (API + local update). No-op for synthetic ids (e.g. live cards_due).
  Future<void> markRead(int id) async {
    if (id <= 0) return;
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
        conceptId: prev.conceptId,
        conceptTerm: prev.conceptTerm,
        read: true,
        createdAt: prev.createdAt,
      );
      notifyListeners();
    }
  }
}
