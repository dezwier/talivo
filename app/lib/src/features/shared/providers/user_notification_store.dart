import 'package:lfd_notifications/inbox.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/services/app_icon_badge_service.dart';

/// The bell's notifications: the shared lfd_notifications inbox
/// (learnfromdata/shared/notifications/SPEC.md) with Talivo's item, cache and badge.
/// Card notifications show on the cards themselves, not in the bell.
class UserNotificationStore extends InboxController<UserNotificationItem> {
  static const _cacheName = 'notifications_v1';

  UserNotificationStore()
      : super(
          api: InboxApi(
            get: (path) => ApiClient().get(path),
            patch: (path) => ApiClient().patch(path),
            post: (path) => ApiClient().post(path),
          ),
          parse: UserNotificationItem.fromJson,
          toJson: (item) => item.toJson(),
          withRead: (item) => item.markedRead(),
          keep: (item) => !item.isCardRelated,
          cache: InboxCache(
            read: (userId) => ApiResponseCache.instance.get(_cacheName, userId, ttl: const Duration(days: 365)),
            write: (userId, json) => ApiResponseCache.instance.set(_cacheName, userId, json),
          ),
          onUnread: AppIconBadgeService.update,
        );
}
