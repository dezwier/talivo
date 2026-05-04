import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';

/// Result of fetching notifications from the API.
class NotificationsResult {
  final List<UserNotificationItem> items;

  const NotificationsResult({required this.items});
}

class NotificationsService {
  /// Fetch current user's notifications from the API.
  /// Returns empty list on error or when not authenticated.
  static Future<NotificationsResult> getNotifications() async {
    try {
      final data = await ApiClient().get('/notifications') as Map<String, dynamic>;
      final list = data['notifications'] as List<dynamic>? ?? [];
      final items = list
          .map((e) => UserNotificationItem.fromJson(e as Map<String, dynamic>))
          .toList();
      return NotificationsResult(items: items);
    } on ApiException {
      return const NotificationsResult(items: []);
    } catch (e) {
      return const NotificationsResult(items: []);
    }
  }

  /// Ensure a card_ready notification exists for this concept (call after creation when jobs complete).
  static Future<bool> ensureCardReady(int conceptId) async {
    try {
      await ApiClient().post('/notifications/ensure-card-ready', body: {'concept_id': conceptId});
      return true;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Ensure a card_edit notification exists for this concept (call after edit when lemma jobs complete).
  static Future<bool> ensureCardEdit(int conceptId) async {
    try {
      await ApiClient().post('/notifications/ensure-card-edit', body: {'concept_id': conceptId});
      return true;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Ensure a batch_ready notification exists (call when dictionary generate-batch has completed for all concepts).
  static Future<bool> ensureBatchReady(int count) async {
    try {
      await ApiClient().post('/notifications/ensure-batch-ready', body: {'count': count});
      return true;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Mark a notification as read.
  static Future<bool> markRead(int notificationId) async {
    try {
      await ApiClient().patch('/notifications/$notificationId/read');
      return true;
    } on ApiException {
      return false;
    } catch (e) {
      return false;
    }
  }
}
