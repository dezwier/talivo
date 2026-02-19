import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter_state.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_island_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';

/// Shared profile content: header card, public topic islands, and calendar.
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

  /// Public topic islands for this user (loaded by parent).
  final List<Topic> publicTopics;
  final bool isLoadingTopics;
  final ValueChanged<Topic>? onTopicUpdated;

  /// Calendar: when null, calendar fetches itself (e.g. drawer). When set (e.g. profile), avoids duplicate API call.
  final PracticeDaily? practiceDaily;
  final bool usePublicEndpoint;
  final ProfileFilterState? filterState;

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
    required this.publicTopics,
    required this.isLoadingTopics,
    this.onTopicUpdated,
    this.practiceDaily,
    this.usePublicEndpoint = false,
    this.filterState,
  });

  @override
  Widget build(BuildContext context) {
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
        ),
        if (isLoadingTopics || publicTopics.isNotEmpty) ...[
          const SizedBox(height: 16),
          TopicIslandCard(
            topics: publicTopics,
            currentUser: currentUser,
            isLoading: isLoadingTopics,
            showCreateButton: false,
            showOnlyPublicTopics: true,
            isReadOnly: true,
            horizontalMargin: horizontalMargin ?? 0,
            hideAvatarAndVisibilityIcon: true,
            onTopicUpdated: onTopicUpdated,
            initialVisibleCount: 3,
            compactListPadding: true,
          ),
          const SizedBox(height: 16),
        ],
        if (!isLoadingTopics && publicTopics.isEmpty) const SizedBox(height: 16),
        ExerciseCalendarCard(
          key: ValueKey('calendar-${user.id}-${practiceDaily?.languageData.length ?? 0}'),
          userId: user.id,
          usePublicEndpoint: usePublicEndpoint,
          filterState: filterState,
          maxBins: 20,
          userCreatedAt: user.createdAt,
          dailyGoal: user.dailyGoal,
          maxMonthsPerRow: 6,
          horizontalMargin: horizontalMargin ?? 0,
          showDailyGoalSelector: false,
          practiceDaily: practiceDaily,
        ),
      ],
    );
  }
}
