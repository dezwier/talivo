part of 'app_home.dart';

/// The trophy a tapped "trophy_awarded" push opens (`{"type": "trophy_awarded", "trophy_id": "<id>"}`).
int? appHomePushTrophyId(String type, PushData data) {
  if (type != 'trophy_awarded') return null;
  return int.tryParse(data['trophy_id']?.toString() ?? '');
}

extension _AppHomePushCoordinator on _TalivoAppHomeState {
  /// Message while the app is open: refresh the notification store so the bell stays in sync.
  void _setupForegroundNotificationRefresh() {
    _foregroundPushSub = LfdPush.onForeground.listen((PushData data) {
      final type = data['type']?.toString() ?? '';
      if (_isFlashcardExportPush(type)) {
        _onFlashcardExportPushWhileOpen(type, data['export_id']?.toString());
      }
      if (!_notificationPushTypeRefreshesStore(type)) return;
      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final uid = auth.currentUser?.id;
      if (uid == null) return;
      Provider.of<UserNotificationStore>(context, listen: false)
          .refreshInBackground(authenticatedUserId: uid);
    });
  }

  static bool _isFlashcardExportPush(String type) =>
      type == 'flashcard_export_ready' || type == 'flashcard_export_failed';

  /// The app is open: update the exports list (an open exports sheet moves on by itself).
  /// No snackbar: the notification in the bell inbox says it.
  Future<void> _onFlashcardExportPushWhileOpen(String type, String? exportId) async {
    if (exportId == null || exportId.isEmpty) return;
    await FlashcardExportsController.instance.refreshFor(exportId);
  }

  static bool _notificationPushTypeRefreshesStore(String type) {
    if (type == 'daily_reminder') return false;
    if (type == 'cards_due' ||
        type == 'batch_ready' ||
        type == 'trophy_awarded' ||
        _isFlashcardExportPush(type)) {
      return true;
    }
    if (type.startsWith('topic_share_request_')) return true;
    if (type == 'friend_request_received' ||
        type == 'friend_request_accepted') {
      return true;
    }
    return false;
  }

  /// Notification tapped (cold start or background): open the right tab (and mode) or topic.
  void _setupPushNotificationOpenHandling() {
    _openedPushSub = LfdPush.onOpen().listen((PushData data) {
      if (!mounted) return;
      final type = data['type']?.toString() ?? '';
      if (_isFlashcardExportPush(type)) {
        // The exports sheet: the PDF opens from there, a failed one is tried again there.
        showFlashcardExportsSheet(context);
      } else if (appHomePushTarget(type, data) case final target?) {
        // Cards due: Learn on Words or Phrases; a Course notification: Learn in Theory mode.
        _openTab(target.tab, mode: target.mode);
        if (type == 'cards_due') {
          Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
              .requestDue();
        }
      } else if (appHomePushTrophyId(type, data) case final trophyId?) {
        // Like the bell: the trophy's drawer.
        unawaited(_openTrophyDrawerForNotification(context, trophyId));
      } else if (type.startsWith('topic_share_request_')) {
        final topicId = int.tryParse(data['topic_id']?.toString() ?? '');
        if (topicId == null) return;
        _openTopicDrawerFromNotification(
          context,
          topicId,
          topicName: data['topic_name']?.toString(),
          actorUserId: int.tryParse(data['actor_user_id']?.toString() ?? ''),
          actorUsername: data['actor_username']?.toString(),
        );
      }
    });
  }
}
