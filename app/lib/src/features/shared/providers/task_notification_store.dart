import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';

const String _keyPrefix = 'task_notifications';
const int _maxPersistedNotifications = 20;
const Duration _maxAge = Duration(hours: 24);

/// Global store for heavy-task completion notifications.
/// Persists per user so they reappear when that user logs in; cleared on logout.
class TaskNotificationStore extends ChangeNotifier {
  TaskNotificationStore();

  int? _currentUserId;
  final List<NotificationItem> _items = [];

  List<NotificationItem> get items => List.unmodifiable(_items);
  int get unreadCount => _items.where((e) => !e.read).length;

  /// Switch to a user (or null on logout). Loads that user's notifications; idempotent if same id.
  Future<void> setUserId(int? userId) async {
    if (userId == _currentUserId) return;
    _currentUserId = userId;
    _items.clear();
    if (userId != null) {
      await _load();
    }
    notifyListeners();
  }

  String get _storageKey => '${_keyPrefix}_${_currentUserId ?? 'guest'}';

  /// Add a completed task notification. Persists under current user (or 'guest' if logged out).
  void add(NotificationItem item) {
    _items.insert(0, item);
    _trimAndPersist();
    notifyListeners();
  }

  /// Add by type and optional payload (convenience).
  void addCompleted(
    HeavyTaskType type, {
    String? title,
    Map<String, dynamic>? payload,
  }) {
    final resolvedTitle = title ?? _defaultTitle(type);
    add(NotificationItem(
      id: '${type.name}_${DateTime.now().millisecondsSinceEpoch}',
      type: type,
      title: resolvedTitle,
      payload: payload,
      read: false,
      createdAt: DateTime.now(),
    ));
  }

  static String _defaultTitle(HeavyTaskType type) {
    switch (type) {
      case HeavyTaskType.cardCreated:
        return 'Card ready';
      case HeavyTaskType.cardEdited:
        return 'Card updated';
      case HeavyTaskType.generateLemmas:
        return 'Lemma generation done';
      case HeavyTaskType.cardsDue:
        return 'A 10-card review is waiting for you!';
      case HeavyTaskType.trophyAwarded:
        return 'Trophy earned';
    }
  }

  void markRead(String id) {
    final i = _items.indexWhere((e) => e.id == id);
    if (i >= 0) {
      _items[i] = _items[i].copyWith(read: true);
      _trimAndPersist();
      notifyListeners();
    }
  }

  void markAllRead() {
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      if (!_items[i].read) {
        _items[i] = _items[i].copyWith(read: true);
        changed = true;
      }
    }
    if (changed) {
      _trimAndPersist();
      notifyListeners();
    }
  }

  void remove(String id) {
    final before = _items.length;
    _items.removeWhere((e) => e.id == id);
    if (_items.length < before) {
      _trimAndPersist();
      notifyListeners();
    }
  }

  /// Clear in-memory list (e.g. on logout). Prefer setUserId(null) so next login loads that user's list.
  void clear() {
    _items.clear();
    _persist();
    notifyListeners();
  }

  void _trimAndPersist() {
    final cutoff = DateTime.now().subtract(_maxAge);
    _items.removeWhere((e) => e.createdAt.isBefore(cutoff));
    while (_items.length > _maxPersistedNotifications) {
      _items.removeLast();
    }
    _persist();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final list = jsonDecode(raw) as List<dynamic>?;
      if (list == null) return;
      _items.clear();
      for (final e in list) {
        try {
          _items.add(NotificationItem.fromJson(e as Map<String, dynamic>));
        } catch (_) {
          // skip invalid entry
        }
      }
      _trimAndPersist();
      notifyListeners();
    } catch (_) {
      // ignore
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _items.map((e) => e.toJson()).toList();
      await prefs.setString(_storageKey, jsonEncode(list));
    } catch (_) {
      // ignore
    }
  }
}
