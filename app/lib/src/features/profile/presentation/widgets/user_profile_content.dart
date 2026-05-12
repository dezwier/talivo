import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter_state.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/summary_statistics_widget.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Shared profile content: header card, trophies, and calendar.
/// Used by [UserProfileDrawer] (leaderboards) and profile screen (own profile).
/// Only difference: profile screen has 3 buttons above this; drawer has none.
class UserProfileContent extends StatelessWidget {
  final User user;
  final User currentUser;
  final SummaryStats? summaryStats;
  final String? statsError;
  final bool isRefreshingStats;
  final bool isUploadingImage;
  final VoidCallback onImageTap;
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
  final bool usePublicEndpoint;
  final ProfileFilterState? filterState;
  final VoidCallback? onAddFriendTap;
  final VoidCallback? onAddFriendDisabledTap;
  final VoidCallback? onReportUserTap;
  final bool isAddFriendDisabled;
  final IconData addFriendIcon;

  const UserProfileContent({
    super.key,
    required this.user,
    required this.currentUser,
    this.summaryStats,
    this.statsError,
    required this.isRefreshingStats,
    required this.isUploadingImage,
    required this.onImageTap,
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
    this.usePublicEndpoint = false,
    this.filterState,
    this.onAddFriendTap,
    this.onAddFriendDisabledTap,
    this.onReportUserTap,
    this.isAddFriendDisabled = false,
    this.addFriendIcon = Icons.person_add_alt_1_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer2<LanguagesProvider, LanguageActivityProvider>(
      builder: (context, languagesProvider, activityProvider, _) {
        final isOwnProfile = user.id == currentUser.id;
        final statsActivityCounts = <String, int>{
          for (final stat in summaryStats?.languageStats ?? const <LanguageStat>[])
            stat.languageCode: stat.lemmaCount,
        };
        final effectiveActivityCounts =
            isOwnProfile ? activityProvider.counts : statsActivityCounts;

        final orderedItems = buildLearningLanguageOrderedItems(
          languages: languagesProvider.languages,
          activityCounts: effectiveActivityCounts,
          displayName: (Language l) => getLanguageDisplayName(context, l),
        );
        final orderedSummaryLanguageCodes = <String>[];
        for (final item in orderedItems) {
          if (item is Language && (effectiveActivityCounts[item.code] ?? 0) > 0) {
            orderedSummaryLanguageCodes.add(item.code);
          }
        }
        if (orderedSummaryLanguageCodes.isEmpty && !isOwnProfile) {
          orderedSummaryLanguageCodes.addAll(
            (summaryStats?.languageStats ?? const <LanguageStat>[])
                .where((s) => s.lemmaCount > 0)
                .map((s) => s.languageCode),
          );
        }
        final visibleLanguageCodes = <String>{};
        for (final item in orderedItems) {
          if (item is Language && (effectiveActivityCounts[item.code] ?? 0) > 0) {
            visibleLanguageCodes.add(item.code);
          }
        }

        if (visibleLanguageCodes.isEmpty && !isOwnProfile) {
          visibleLanguageCodes.addAll(
            statsActivityCounts.entries
                .where((entry) => entry.value > 0)
                .map((entry) => entry.key),
          );
        }
        final hasSummaryLanguageTiles = visibleLanguageCodes.isNotEmpty ||
            ((summaryStats?.languageStats ?? const <LanguageStat>[])
                .any((s) => s.lemmaCount > 0));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileHeaderCard(
              currentUser: user,
              summaryStats: summaryStats,
              statsError: statsError,
              isRefreshingStats: isRefreshingStats,
              isUploadingImage: isUploadingImage,
              onImageTap: onImageTap,
              onRetryStats: onRetryStats,
              showSettingsButton: showSettingsButton,
              showLogoutButton: showLogoutButton,
              isReadOnly: isReadOnly,
              horizontalMargin: horizontalMargin ?? 0,
              trophies: trophies,
              visibleLanguageCodes: visibleLanguageCodes,
              orderedLanguageCodes: orderedSummaryLanguageCodes,
              isLoadingTrophies: isLoadingTrophies,
              onAddFriendTap: user.id == currentUser.id ? null : onAddFriendTap,
              onAddFriendDisabledTap:
                  user.id == currentUser.id ? null : onAddFriendDisabledTap,
              onReportUserTap: user.id == currentUser.id ? null : onReportUserTap,
              isAddFriendDisabled:
                  user.id == currentUser.id ? false : isAddFriendDisabled,
              addFriendIcon: addFriendIcon,
            ),
            if (hasSummaryLanguageTiles) ...[
              const SizedBox(height: 16),
              SummaryStatisticsWidget(
                summaryStats: summaryStats,
                languages: languagesProvider.languages,
                activityCounts: effectiveActivityCounts,
                orderedLanguageCodes: orderedSummaryLanguageCodes,
                horizontalMargin: horizontalMargin ?? 0,
              ),
              const SizedBox(height: 16),
            ] else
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
            ),
          ],
        );
      },
    );
  }
}
