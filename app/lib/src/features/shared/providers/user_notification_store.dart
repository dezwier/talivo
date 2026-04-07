import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';
import 'package:archipelago/src/features/shared/services/app_icon_badge_service.dart';

/// Store for server-backed user notifications (topic followed, topic shared, cards_due, card_ready).
/// Holds live cards_due_count from API so the bell can show "cards due" when >= 10.
/// Badge shows unread count; opening the panel marks current items as "seen for badge" (badge goes to 0)
/// without marking them read on the server. Only tapping a notification marks it read (and syncs).
class UserNotificationStore extends ChangeNotifier {
  final List<UserNotificationItem> _items = [];
  int _cardsDueCount = 0;
  bool _isLoading = false;
  final Set<int> _seenForBadgeIds = {};

  List<UserNotificationItem> get items => List.unmodifiable(_items);
  int get cardsDueCount => _cardsDueCount;
  int get unreadCount => _items.where((e) => !e.read).length;
  bool get isLoading => _isLoading;

  /// Unread count for the bell badge: excludes items already "seen" when user opened the panel.
  int get unreadCountForBadge =>
      _items.where((e) => !e.read && !_seenForBadgeIds.contains(e.id)).length;

  /// Call when user opens the notification panel: badge goes to 0, but notifications stay unread until tapped.
  void markCurrentAsSeenForBadge() {
    bool changed = false;
    for (final e in _items) {
      if (_seenForBadgeIds.add(e.id)) changed = true;
    }
    if (changed) {
      notifyListeners();
      AppIconBadgeService.update(unreadCountForBadge);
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
    } catch (_) {
      // keep existing list on error
    } finally {
      _isLoading = false;
      notifyListeners();
      AppIconBadgeService.update(unreadCountForBadge);
    }
  }

  /// Clear notifications (e.g. on logout).
  void clear() {
    _items.clear();
    _cardsDueCount = 0;
    _seenForBadgeIds.clear();
    notifyListeners();
    AppIconBadgeService.clear();
  }

  /// Mark all unread notifications as read (API + local update). Skips synthetic ids (e.g. id <= 0).
  Future<void> markAllRead() async {
    final unreadIds = _items.where((e) => !e.read && e.id > 0).map((e) => e.id).toList();
    for (final id in unreadIds) {
      await markRead(id);
    }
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
        batchCount: prev.batchCount,
        trophyId: prev.trophyId,
        trophyCategory: prev.trophyCategory,
        trophyPeriodType: prev.trophyPeriodType,
        trophyLanguageCode: prev.trophyLanguageCode,
        trophyPeriodStart: prev.trophyPeriodStart,
        read: true,
        createdAt: prev.createdAt,
      );
      notifyListeners();
      AppIconBadgeService.update(unreadCountForBadge);
    }
  }
}
