import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_island_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercises_daily_chart_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/constants/app_colors.dart';

class UserProfileDrawer extends StatefulWidget {
  final User viewedUser;
  final User currentUser; // Current logged-in user (for API calls)

  const UserProfileDrawer({
    super.key,
    required this.viewedUser,
    required this.currentUser,
  });

  @override
  State<UserProfileDrawer> createState() => _UserProfileDrawerState();
}

class _UserProfileDrawerState extends State<UserProfileDrawer> {
  SummaryStats? _summaryStats;
  PracticeDaily? _practiceDaily;
  String _practiceMetricType = 'exercises';
  bool _isCumulative = false;
  bool _isLoadingStats = true;
  bool _isLoadingTopics = true;
  String? _statsError;
  List<Topic> _topics = [];
  List<Language> _languages = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadStatistics(),
      _loadTopics(),
      _loadLanguages(),
    ]);
  }

  Future<void> _loadStatistics() async {
    setState(() {
      _isLoadingStats = true;
      _statsError = null;
    });

    try {
      // Load summary stats for the viewed user (using public endpoint)
      final summaryResult = await StatisticsService.getLanguageSummaryStats(
        userId: widget.viewedUser.id,
        usePublicEndpoint: true, // Use public endpoint to view other user's stats
        includeLemmas: true,
        includePhrases: true,
        topicIds: null, // Show all topics
        includeWithoutTopic: true,
      );

      // Load practice daily data (using public endpoint)
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: widget.viewedUser.id,
        usePublicEndpoint: true, // Use public endpoint to view other user's stats
        metricType: _practiceMetricType,
        cumulative: _isCumulative,
        includeLemmas: true,
        includePhrases: true,
        topicIds: null,
        includeWithoutTopic: true,
      );

      if (mounted) {
        setState(() {
          if (summaryResult['success'] == true) {
            _summaryStats = summaryResult['data'] as SummaryStats;
          } else {
            _statsError = summaryResult['message'] as String? ?? 'Failed to load statistics';
          }

          if (practiceDailyResult['success'] == true) {
            _practiceDaily = practiceDailyResult['data'] as PracticeDaily;
          }

          _isLoadingStats = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statsError = 'Error loading statistics: ${e.toString()}';
          _isLoadingStats = false;
        });
      }
    }
  }

  Future<void> _loadTopics() async {
    setState(() {
      _isLoadingTopics = true;
    });

    try {
      // Load all topics and filter to public ones for this user
      final allTopics = await TopicService.getTopics();
      final publicTopics = allTopics
          .where((topic) =>
              topic.visibility == 'public' &&
              topic.createdByUserId == widget.viewedUser.id)
          .toList();

      if (mounted) {
        setState(() {
          _topics = publicTopics;
          _isLoadingTopics = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingTopics = false;
        });
      }
    }
  }

  Future<void> _loadLanguages() async {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    if (mounted) {
      setState(() {
        _languages = languagesProvider.languages;
      });
    }
  }

  void _onPracticeMetricTypeChanged(String newMetricType) {
    setState(() {
      _practiceMetricType = newMetricType;
    });
    _loadStatistics();
  }

  void _onCumulativeChanged(bool cumulative) {
    setState(() {
      _isCumulative = cumulative;
    });
    _loadStatistics();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Content
          Flexible(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Profile header card (read-only)
                    ProfileHeaderCard(
                      currentUser: widget.viewedUser,
                      summaryStats: _summaryStats,
                      statsError: _statsError,
                      isRefreshingStats: _isLoadingStats,
                      isUploadingImage: false,
                      onImageTap: () {}, // No-op in read-only mode
                      onRetryStats: _loadStatistics,
                      showSettingsButton: false,
                      showLogoutButton: false,
                      isReadOnly: true,
                      horizontalMargin: 0,
                    ),
                    const SizedBox(height: 16),
                    // Topic islands card (read-only, public only)
                    TopicIslandCard(
                      topics: _topics,
                      currentUser: widget.viewedUser,
                      isLoading: _isLoadingTopics,
                      showCreateButton: false,
                      showOnlyPublicTopics: true,
                      isReadOnly: true,
                      horizontalMargin: 0,
                    ),
                    const SizedBox(height: 16),
                    // Daily chart (read-only)
                    ExercisesDailyChartCard(
                      key: ValueKey('practice-daily-${_practiceMetricType}-${_isCumulative}'),
                      practiceDaily: _practiceDaily,
                      languages: _languages,
                      initialMetricType: _practiceMetricType,
                      onMetricTypeChanged: _onPracticeMetricTypeChanged,
                      isCumulative: _isCumulative,
                      onCumulativeChanged: _onCumulativeChanged,
                      horizontalMargin: 0,
                    ),
                    const SizedBox(height: 16),
                    // Calendar (read-only, showing viewed user's data)
                    ExerciseCalendarCard(
                      key: ValueKey('calendar-${widget.viewedUser.id}'),
                      userId: widget.viewedUser.id,
                      usePublicEndpoint: true, // Use public endpoint to view other user's calendar
                      filterState: null, // No filters for read-only view
                      maxBins: widget.viewedUser.leitnerMaxBins,
                      userCreatedAt: widget.viewedUser.createdAt,
                      dailyGoal: widget.viewedUser.dailyGoal,
                      maxMonthsPerRow: 6,
                      horizontalMargin: 0,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper function to show user profile drawer
void showUserProfileDrawer({
  required BuildContext context,
  required User viewedUser,
  required User currentUser,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => UserProfileDrawer(
      viewedUser: viewedUser,
      currentUser: currentUser,
    ),
  );
}

