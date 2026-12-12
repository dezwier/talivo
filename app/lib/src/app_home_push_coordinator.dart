part of 'app_home.dart';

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

  /// The app is open: update the exports list (an open exports sheet moves on by itself)
  /// and say so; the PDF opens from the list or the exports sheet.
  Future<void> _onFlashcardExportPushWhileOpen(String type, String? exportId) async {
    if (exportId == null || exportId.isEmpty) return;
    await FlashcardExportsController.instance.refreshFor(exportId);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    if (type == 'flashcard_export_ready') {
      AppSnackbar.showSuccess(context, l10n.exportReadyMessage);
    } else {
      AppSnackbar.showError(context, l10n.exportFailedMessage);
    }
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

  /// Notification tapped (cold start or background): open the right tab or topic.
  void _setupPushNotificationOpenHandling() {
    _openedPushSub = LfdPush.onOpen().listen((PushData data) {
      if (!mounted) return;
      final type = data['type']?.toString() ?? '';
      if (_isFlashcardExportPush(type)) {
        // Ready: the exports sheet opens the PDF (share sheet) once it has it; failed: try again there.
        final exportId = data['export_id']?.toString();
        showFlashcardExportsSheet(
          context,
          openExportId: type == 'flashcard_export_ready' ? exportId : null,
        );
      } else if (type == 'cards_due') {
        _mutateHomeState(() => _currentIndex = AppHomeTabIndex.learn);
        Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
            .request();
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
