import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/streaks_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_languages_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Shared profile content: header card, trophies, languages, and calendar.
/// Used by [UserProfileDrawer] (leaderboards) and profile screen (own profile).
/// Only difference: profile screen has 3 buttons above this; drawer has none.
class UserProfileContent extends StatelessWidget {
  final User user;
  final User currentUser;
  final SummaryStats? summaryStats;
  final String? statsError;
  final bool isRefreshingStats;
  final VoidCallback? onRetryStats;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onLogoutTap;
  final bool showSettingsButton;
  final bool showLogoutButton;
  final bool isReadOnly;
  final double? horizontalMargin;

  /// Trophies for this user (loaded by parent).
  final List<Trophy> trophies;
  final bool isLoadingTrophies;

  /// Calendar: when null, calendar fetches itself (e.g. drawer). When set (e.g. profile), avoids duplicate API call.
  final PracticeDaily? practiceDaily;

  /// The parent is still loading [practiceDaily]; the calendar pulses meanwhile.
  final bool isLoadingPracticeDaily;
  final bool usePublicEndpoint;
  final ProfileFilter? filterState;
  final VoidCallback? onAddFriendTap;
  final VoidCallback? onAddFriendDisabledTap;
  final VoidCallback? onReportUserTap;
  final bool isAddFriendDisabled;
  final IconData addFriendIcon;
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;

  const UserProfileContent({
    super.key,
    required this.user,
    required this.currentUser,
    this.summaryStats,
    this.statsError,
    required this.isRefreshingStats,
    this.onRetryStats,
    this.onSettingsTap,
    this.onLogoutTap,
    this.showSettingsButton = true,
    this.showLogoutButton = true,
    this.isReadOnly = false,
    this.horizontalMargin,
    this.trophies = const [],
    this.isLoadingTrophies = false,
    this.practiceDaily,
    this.isLoadingPracticeDaily = false,
    this.usePublicEndpoint = false,
    this.filterState,
    this.onAddFriendTap,
    this.onAddFriendDisabledTap,
    this.onReportUserTap,
    this.isAddFriendDisabled = false,
    this.addFriendIcon = Icons.person_add_alt_1_outlined,
    this.onDeleteLanguageProgress,
    this.belowHeader,
  });

  /// Between the header and the languages (Premium, on a free learner's own profile).
  final Widget? belowHeader;

  @override
  Widget build(BuildContext context) {
    return Consumer2<LanguagesProvider, LanguageActivityProvider>(
      builder: (context, languagesProvider, activityProvider, _) {
        final isOwnProfile = user.id == currentUser.id;
        final activityCounts =
            isOwnProfile ? activityProvider.counts : const <String, int>{};
        final sortMetrics = sortMetricsFromLanguageStats(
          summaryStats?.languageStats ?? const <LanguageStat>[],
          activityCounts: isOwnProfile ? activityCounts : null,
        );
        final orderedSummaryLanguageCodes = orderedProfileLanguageCodes(
          sortMetrics: sortMetrics,
        );
        final learningLanguageCode =
            (user.langLearning ?? '').trim().toLowerCase();
        final languageEntries = LearningLanguageEntry.build(
          currentCode: learningLanguageCode,
          orderedCodes: orderedSummaryLanguageCodes,
          stats: summaryStats?.languageStats,
          nameFor: (code) => _languageName(
            context,
            languagesProvider.languages,
            code,
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileHeaderCard(
              currentUser: user,
              summaryStats: summaryStats,
              statsError: statsError,
              isRefreshingStats: isRefreshingStats,
              onRetryStats: onRetryStats,
              showSettingsButton: showSettingsButton,
              showLogoutButton: showLogoutButton,
              isReadOnly: isReadOnly,
              horizontalMargin: horizontalMargin ?? 0,
              trophies: trophies,
              orderedLanguageCodes: orderedSummaryLanguageCodes,
              isLoadingTrophies: isLoadingTrophies,
              onAddFriendTap: user.id == currentUser.id ? null : onAddFriendTap,
              onAddFriendDisabledTap:
                  user.id == currentUser.id ? null : onAddFriendDisabledTap,
              onReportUserTap:
                  user.id == currentUser.id ? null : onReportUserTap,
              isAddFriendDisabled:
                  user.id == currentUser.id ? false : isAddFriendDisabled,
              addFriendIcon: addFriendIcon,
              showPremiumBadge: isOwnProfile && user.isSubscriber,
            ),
            if (belowHeader != null) ...[
              const SizedBox(height: 16),
              belowHeader!,
            ],
            const SizedBox(height: 16),
            LearningLanguagesCard(
              entries: languageEntries,
              isLoading: summaryStats == null && statsError == null,
              horizontalMargin: horizontalMargin ?? 0,
              onDeleteLanguageProgress: isOwnProfile && !isReadOnly
                  ? onDeleteLanguageProgress
                  : null,
            ),
            const SizedBox(height: 16),
            StreaksCard(
              key: ValueKey('streaks-${user.id}'),
              userId: user.id,
              public: usePublicEndpoint,
              horizontalMargin: horizontalMargin ?? 0,
              revision: (summaryStats, practiceDaily),
            ),
            const SizedBox(height: 16),
            ExerciseCalendarCard(
              key: ValueKey(
                  'calendar-${user.id}-${practiceDaily?.languageData.length ?? 0}'),
              userId: user.id,
              usePublicEndpoint: usePublicEndpoint,
              filterState: filterState,
              maxBins: 20,
              userCreatedAt: user.createdAt,
              dailyGoal: user.dailyGoal,
              maxMonthsPerRow: 6,
              horizontalMargin: horizontalMargin ?? 0,
              showDailyGoalSelector: !isReadOnly && user.id == currentUser.id,
              practiceDaily: practiceDaily,
              isLoading: isLoadingPracticeDaily,
            ),
          ],
        );
      },
    );
  }

  String _languageName(
    BuildContext context,
    List<Language> languages,
    String code,
  ) {
    if (code.isEmpty) return '';
    for (final language in languages) {
      if (language.code == code) {
        return getLanguageDisplayName(context, language);
      }
    }
    return code.toUpperCase();
  }
}
