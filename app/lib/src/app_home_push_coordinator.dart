part of 'app_home.dart';

extension _AppHomePushCoordinator on _TalivoAppHomeState {
  /// Foreground FCM: refresh notification store so the bell stays in sync without app restart.
  void _setupForegroundNotificationRefresh() {
    if (kIsWeb) return;
    try {
      _foregroundPushSub =
          FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        final type = msg.data['type']?.toString() ?? '';
        if (!_notificationPushTypeRefreshesStore(type)) return;
        if (!mounted) return;
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final uid = auth.currentUser?.id;
        if (uid == null) return;
        Provider.of<UserNotificationStore>(context, listen: false)
            .refreshInBackground(authenticatedUserId: uid);
      });
    } catch (_) {
      // Firebase not configured
    }
  }

  static bool _notificationPushTypeRefreshesStore(String type) {
    if (type == 'daily_reminder') return false;
    if (type == 'cards_due' ||
        type == 'batch_ready' ||
        type == 'trophy_awarded') {
      return true;
    }
    if (type.startsWith('topic_share_request_')) return true;
    if (type == 'friend_request_received' ||
        type == 'friend_request_accepted') {
      return true;
    }
    return false;
  }

  /// When user opens app from a push (cold start or background), navigate to the right tab.
  void _setupPushNotificationOpenHandling() {
    if (kIsWeb) return;
    try {
      PushNotificationService.init().then((_) {
        FirebaseMessaging.instance
            .getInitialMessage()
            .then((RemoteMessage? msg) {
          if (msg?.data['type'] == 'cards_due' && mounted) {
            _mutateHomeState(() => _currentIndex = AppHomeTabIndex.cards);
            Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
                .request();
          } else if (msg?.data['type']
                      ?.toString()
                      .startsWith('topic_share_request_') ==
                  true &&
              mounted) {
            final rawTopicId = msg?.data['topic_id'];
            final topicId =
                rawTopicId != null ? int.tryParse(rawTopicId.toString()) : null;
            final topicName = msg?.data['topic_name']?.toString();
            final actorUsername = msg?.data['actor_username']?.toString();
            final rawActorUserId = msg?.data['actor_user_id'];
            final actorUserId = rawActorUserId != null
                ? int.tryParse(rawActorUserId.toString())
                : null;
            if (topicId != null) {
              _openTopicDrawerFromNotification(
                context,
                topicId,
                topicName: topicName,
                actorUserId: actorUserId,
                actorUsername: actorUsername,
              );
            }
          }
        });
      });
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
        if (msg.data['type'] == 'cards_due' && mounted) {
          _mutateHomeState(() => _currentIndex = AppHomeTabIndex.cards);
          Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
              .request();
        } else if (msg.data['type']
                .toString()
                .startsWith('topic_share_request_') &&
            mounted) {
          final rawTopicId = msg.data['topic_id'];
          final topicId =
              rawTopicId != null ? int.tryParse(rawTopicId.toString()) : null;
          final topicName = msg.data['topic_name']?.toString();
          final actorUsername = msg.data['actor_username']?.toString();
          final rawActorUserId = msg.data['actor_user_id'];
          final actorUserId = rawActorUserId != null
              ? int.tryParse(rawActorUserId.toString())
              : null;
          if (topicId != null) {
            _openTopicDrawerFromNotification(
              context,
              topicId,
              topicName: topicName,
              actorUserId: actorUserId,
              actorUsername: actorUsername,
            );
          }
        }
      });
    } catch (_) {
      // Firebase not configured
    }
  }
}
