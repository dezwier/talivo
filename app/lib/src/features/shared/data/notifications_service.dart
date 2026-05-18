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
