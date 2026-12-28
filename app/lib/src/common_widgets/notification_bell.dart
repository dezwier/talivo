import 'package:flutter/material.dart';
import 'package:lfd_notifications/inbox.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// The app bar bell: the shared lfd_notifications [InboxBell] with Talivo's rows
/// (cards due, new languages, trophies, flashcard exports, topic sharing, friend requests) and routing.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.onTapItem});

  /// The app opens the right screen (Learn tab, trophy, topic or profile drawer).
  final void Function(HeavyTaskType type, Map<String, dynamic>? payload) onTapItem;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InboxBell<UserNotificationItem>(
      inbox: Provider.of<UserNotificationStore>(context, listen: false),
      userId: () => Provider.of<AuthProvider>(context, listen: false).currentUser?.id,
      tile: _tile,
      sort: (a, b) => b.createdAt.compareTo(a.createdAt),
      onTap: _route,
      iconColor: Theme.of(context).colorScheme.onSurface,
      badgeColor: Colors.red,
      badgeTextColor: Colors.white,
      markAllReadLabel: l10n.notificationMarkAllAsRead,
      emptyLabel: l10n.notificationNoNotificationsYet,
      style: InboxPanelStyle(
        title: TextStyle(fontSize: AppTypography.scaleFontSize(15)),
        subtitle: TextStyle(fontSize: AppTypography.scaleFontSize(12)),
        time: TextStyle(fontSize: AppTypography.scaleFontSize(11)),
        action: TextStyle(fontSize: AppTypography.scaleFontSize(12)),
        empty: TextStyle(fontSize: AppTypography.scaleFontSize(14)),
      ),
    );
  }

  void _route(UserNotificationItem item) {
    if (item.isCardsDue) {
      onTapItem(HeavyTaskType.cardsDue, {
        'due_words_count': item.dueWordsCount,
        'due_sentences_count': item.dueSentencesCount,
      });
    } else if (item.isBatchReady) {
      onTapItem(HeavyTaskType.generateLemmas, null);
    } else if (item.isTrophyAwarded) {
      onTapItem(HeavyTaskType.trophyAwarded, {'trophyId': item.trophyId});
    } else if (item.isTopicShareRelated) {
      onTapItem(HeavyTaskType.topicShare, {
        'topicId': item.topicId,
        'topicName': item.topicName,
        'actorUserId': item.actorUserId,
        'actorUsername': item.actorUsername,
      });
    } else if (item.isFlashcardExport) {
      onTapItem(HeavyTaskType.flashcardExport, {
        'exportId': item.flashcardExportId,
      });
    } else if (item.isFriendRequestRelated) {
      onTapItem(HeavyTaskType.friendRequest, {
        'actorUserId': item.actorUserId,
        'showActions': item.type == 'friend_request_received',
      });
    }
  }

  static InboxTile? _tile(BuildContext context, UserNotificationItem item) {
    final l10n = AppLocalizations.of(context)!;
    final time = item.createdAt;
    if (item.isCardsDue) {
      return InboxTile(
        icon: Icons.school,
        title: _cardsDueTitle(context, l10n),
        titleMaxLines: 2,
        subtitle: l10n.notificationTapToGoToLearn,
        time: time,
      );
    }
    if (item.isBatchReady) {
      final count = item.batchCount ?? 0;
      return InboxTile(
        icon: Icons.auto_awesome,
        title: l10n.notificationNewLanguagesGenerated,
        titleMaxLines: 1,
        subtitle: count == 1
            ? l10n.notificationBatchOneCardUpdated
            : (count > 0 ? l10n.notificationBatchCardsUpdated(count) : l10n.notificationBatchReady),
        subtitleMaxLines: 1,
        time: time,
      );
    }
    if (item.isTrophyAwarded) {
      return InboxTile(
        icon: Icons.emoji_events_outlined,
        title: l10n.notificationTrophyEarned,
        titleMaxLines: 1,
        subtitle: _trophySubtitle(context, item, l10n),
        subtitleMaxLines: 2,
        time: time,
      );
    }
    if (item.isFlashcardExport) {
      final ready = item.isFlashcardExportReady;
      final count = item.batchCount ?? 0;
      final action = ready ? l10n.notificationExportTapToOpen : l10n.notificationExportTapToRetry;
      return InboxTile(
        icon: ready ? Icons.picture_as_pdf_outlined : Icons.error_outline,
        title: ready ? l10n.exportReadyMessage : l10n.exportFailedMessage,
        titleMaxLines: 1,
        subtitle: count > 0 ? '${l10n.exportCardCount(count)} · $action' : action,
        subtitleMaxLines: 1,
        time: time,
      );
    }
    if (item.isTopicShareRelated) {
      final actor = item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone';
      final title = switch (item.type) {
        'topic_share_request_received' => l10n.notificationTopicShareRequestReceivedTitle(actor),
        'topic_share_request_accepted' => l10n.notificationTopicShareRequestAcceptedTitle(actor),
        'topic_share_request_declined' => l10n.notificationTopicShareRequestDeclinedTitle(actor),
        'topic_share_request_cancelled' =>
          item.title.isNotEmpty ? item.title : l10n.notificationTopicShareAccessRemovedTitle(actor),
        'topic_share_request_role_co_owner' => l10n.notificationTopicShareMadeCoOwnerTitle(actor),
        'topic_share_request_role_viewer' => l10n.notificationTopicShareMadeViewerTitle(actor),
        _ => item.actorUsername.isEmpty ? 'Sharing updated' : 'Sharing updated · ${item.actorUsername}',
      };
      // A request shows only the topic island's name; the others fall back to a hint.
      final subtitle = item.isTopicShareRequestReceived || item.topicName.isNotEmpty
          ? item.topicName
          : 'Tap to open topic';
      return InboxTile(icon: Icons.share_outlined, title: title, subtitle: subtitle, time: time);
    }
    if (item.isFriendRequestRelated) {
      final actor = item.actorUsername.isNotEmpty ? item.actorUsername : 'Someone';
      final accepted = item.isFriendRequestAccepted;
      return InboxTile(
        icon: Icons.person_add_alt_1_outlined,
        title: accepted ? '$actor accepted your friend request' : '$actor sent you a friend request',
        subtitle: accepted ? 'Tap to open profile' : 'Tap to review',
        time: time,
      );
    }
    return null;
  }

  static String _cardsDueTitle(BuildContext context, AppLocalizations l10n) {
    final langCode = Provider.of<AuthProvider>(context, listen: false).currentUser?.langLearning;
    Language? language;
    if (langCode != null) {
      for (final candidate in Provider.of<LanguagesProvider>(context, listen: false).languages) {
        if (candidate.code == langCode) {
          language = candidate;
          break;
        }
      }
    }
    final languageLabel = language != null ? getLanguageDisplayName(context, language) : (langCode ?? '');
    return languageLabel.isEmpty
        ? l10n.settingsNotificationsCardsDueMessageFallback
        : l10n.settingsNotificationsCardsDueMessage(languageLabel);
  }

  /// "Category · subject · period · language. Tap to view"
  static String _trophySubtitle(BuildContext context, UserNotificationItem item, AppLocalizations l10n) {
    final cat = item.trophyCategory;
    final categoryLabel = cat == null || cat.isEmpty
        ? null
        : switch (cat) {
            'write' => l10n.leaderboardLeaderboardCreated,
            'learn' => l10n.leaderboardLeaderboardLearning,
            'graduate' => l10n.leaderboardLeaderboardGraduated,
            _ => cat,
          };
    final subjectLabel = item.trophySubject == null || cat == 'write'
        ? null
        : switch (StudyMode.fromSubject(item.trophySubject)) {
            StudyMode.symbols => l10n.studyModeSymbols,
            StudyMode.vocabulary => l10n.studyModeVocabulary,
            StudyMode.phrases => l10n.studyModePhrases,
            StudyMode.theory => l10n.studyModeTheory,
          };
    final period = item.trophyPeriodType;
    final periodLabel = period == null || period.isEmpty
        ? null
        : switch (period) {
            'week' => l10n.notificationTrophyPeriodWeek,
            'month' => l10n.notificationTrophyPeriodMonth,
            'year' => l10n.notificationTrophyPeriodYear,
            _ => period,
          };
    final langCode = item.trophyLanguageCode;
    final langLabel = (langCode == null || langCode.isEmpty)
        ? l10n.notificationTrophyAllLanguages
        : getLanguageDisplayName(
            context,
            Language(code: langCode, name: langCode, hasGender: false, hasMultipleArticles: false, hasTts: false),
          );
    final detail = [
      if (categoryLabel != null) categoryLabel,
      if (subjectLabel != null) subjectLabel,
      if (periodLabel != null) periodLabel,
      langLabel,
    ].join(' · ');
    return '$detail. ${l10n.notificationTapToView}';
  }
}
