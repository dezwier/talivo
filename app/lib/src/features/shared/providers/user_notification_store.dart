import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/services/app_icon_badge_service.dart';

/// Server-backed user notifications (cards_due, card_ready, topic share, etc.).
///
/// Stale-while-revalidate: [hydrate] loads from disk; [refreshInBackground] /
/// [refreshAndWait] sync from API. Opening the bell does not block on network.
/// Badge uses unread count; opening the panel marks items "seen for badge"
/// without server read. Tapping marks read (optimistic + rollback on failure).
class UserNotificationStore extends ChangeNotifier {
  static const String _cacheName = 'notifications_v1';
  static const Duration _cacheTtl = Duration(days: 365);

  final List<UserNotificationItem> _items = [];
  int? _activeUserId;
  bool _isLoading = false;
  bool _isRefreshingInBackground = false;
  Future<void>? _inFlightRefresh;
  int? _inFlightRefreshUserId;
  int _fetchGeneration = 0;
  final Set<int> _seenForBadgeIds = {};

  List<UserNotificationItem> get items => List.unmodifiable(_items);
  int get unreadCount => _items.where((e) => !e.read).length;
  bool get isLoading => _isLoading;
  bool get isRefreshingInBackground => _isRefreshingInBackground;

  /// Unread count for the bell badge: excludes items already "seen" when user opened the panel.
  int get unreadCountForBadge =>
      _items.where((e) => !e.read && !_seenForBadgeIds.contains(e.id)).length;

  /// Load last persisted notifications for [userId] (cold start / after login).
  Future<void> hydrate(int? userId) async {
    if (userId == null) return;
    if (_activeUserId != userId) {
      _items.clear();
      _seenForBadgeIds.clear();
      _activeUserId = userId;
      // Invalidate any in-flight refresh belonging to another account.
      _fetchGeneration++;
      _inFlightRefresh = null;
      _inFlightRefreshUserId = null;
      _isRefreshingInBackground = false;
    }
    try {
      final raw = await ApiResponseCache.instance.get(
        _cacheName,
        userId,
        ttl: _cacheTtl,
      );
      if (raw == null) return;
      if (_activeUserId != userId) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final list = decoded['notifications'] as List<dynamic>? ?? [];
      _items
        ..clear()
        ..addAll(
          list
              .map(
                (e) => UserNotificationItem.fromJson(e as Map<String, dynamic>),
              )
              .where((e) => !e.isCardRelated),
        );
      notifyListeners();
      AppIconBadgeService.update(unreadCount);
    } catch (e, st) {
      debugPrint('UserNotificationStore.hydrate failed: $e\n$st');
    }
  }

  /// Call when user opens the notification panel: badge goes to 0, but notifications stay unread until tapped.
  void markCurrentAsSeenForBadge() {
    var changed = false;
    for (final e in _items) {
      if (_seenForBadgeIds.add(e.id)) changed = true;
    }
    if (changed) {
      notifyListeners();
      AppIconBadgeService.update(unreadCount);
    }
  }

  /// Binds persistence user id when provided (so disk cache works even if [hydrate] was skipped).
  void _bindAuthenticatedUser(int? authenticatedUserId) {
    if (authenticatedUserId == null) return;
    if (_activeUserId != null && _activeUserId != authenticatedUserId) {
      _items.clear();
      _seenForBadgeIds.clear();
      _fetchGeneration++;
      _inFlightRefresh = null;
      _inFlightRefreshUserId = null;
      _isRefreshingInBackground = false;
    }
    _activeUserId = authenticatedUserId;
  }

  /// Non-blocking refresh; concurrent calls share one in-flight request.
  Future<void> refreshInBackground({int? authenticatedUserId}) {
    _bindAuthenticatedUser(authenticatedUserId);
    final uid = _activeUserId;
    if (_inFlightRefresh != null && _inFlightRefreshUserId == uid) {
      return _inFlightRefresh!;
    }
    // Different user (or no in-flight): start a new fetch; stale completion is ignored.
    final generation = ++_fetchGeneration;
    _isRefreshingInBackground = true;
    notifyListeners();
    _inFlightRefreshUserId = uid;
    _inFlightRefresh = _fetchAndApply(generation: generation, userId: uid)
        .whenComplete(() {
      if (generation != _fetchGeneration) return;
      _inFlightRefresh = null;
      _inFlightRefreshUserId = null;
      _isRefreshingInBackground = false;
      notifyListeners();
      AppIconBadgeService.update(unreadCount);
    });
    return _inFlightRefresh!;
  }

  /// Await a fresh fetch (e.g. pull-to-refresh). Coalesces with [refreshInBackground].
  Future<void> refreshAndWait({int? authenticatedUserId}) async {
    _bindAuthenticatedUser(authenticatedUserId);
    _isLoading = true;
    notifyListeners();
    try {
      await refreshInBackground(authenticatedUserId: authenticatedUserId);
    } finally {
      _isLoading = false;
      notifyListeners();
      AppIconBadgeService.update(unreadCount);
    }
  }

  Future<void> _fetchAndApply({
    required int generation,
    required int? userId,
  }) async {
    try {
      final result = await NotificationsService.getNotifications();
      if (generation != _fetchGeneration || _activeUserId != userId) {
        return;
      }
      _items
        ..clear()
        ..addAll(result.items.where((e) => !e.isCardRelated));
      await _persistItems();
    } catch (e, st) {
      debugPrint('UserNotificationStore._fetchAndApply: $e\n$st');
    }
  }

  Future<void> _persistItems() async {
    final uid = _activeUserId;
    if (uid == null) return;
    try {
      await ApiResponseCache.instance.set(
        _cacheName,
        uid,
        {
          'notifications': _items.map((e) => e.toJson()).toList(),
        },
      );
    } catch (e, st) {
      debugPrint('UserNotificationStore._persistItems: $e\n$st');
    }
  }

  /// Clear in-memory state (e.g. on logout). Disk cache for the user is cleared by [AuthProvider.logout].
  void clear() {
    _fetchGeneration++;
    _items.clear();
    _seenForBadgeIds.clear();
    _activeUserId = null;
    _inFlightRefresh = null;
    _inFlightRefreshUserId = null;
    _isLoading = false;
    _isRefreshingInBackground = false;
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

  /// Mark a notification as read (optimistic local update, then API; rollback on failure).
  Future<void> markRead(int id) async {
    if (id <= 0) return;
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final prev = _items[index];
    if (prev.read) return;
    final userIdAtStart = _activeUserId;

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
    AppIconBadgeService.update(unreadCount);
    await _persistItems();

    final ok = await NotificationsService.markRead(id);
    if (_activeUserId != userIdAtStart) return;
    if (!ok) {
      final rollbackIndex = _items.indexWhere((e) => e.id == id);
      if (rollbackIndex < 0) return;
      _items[rollbackIndex] = prev;
      notifyListeners();
      AppIconBadgeService.update(unreadCount);
      await _persistItems();
    }
  }
}
