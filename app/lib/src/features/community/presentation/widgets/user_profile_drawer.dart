import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/user_profile_content.dart';
import 'package:archipelago/src/constants/app_colors.dart';

class UserProfileDrawer extends StatefulWidget {
  final User viewedUser;
  final User currentUser; // Current logged-in user (for API calls)
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  const UserProfileDrawer({
    super.key,
    required this.viewedUser,
    required this.currentUser,
    this.scrollController,
  });

  @override
  State<UserProfileDrawer> createState() => _UserProfileDrawerState();
}

class _UserProfileDrawerState extends State<UserProfileDrawer> {
  SummaryStats? _summaryStats;
  bool _isLoadingStats = true;
  bool _isLoadingTopics = true;
  String? _statsError;
  List<Topic> _topics = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadStatistics(),
      _loadTopics(),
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
        topicIds: null, // Show all topics
        includeWithoutTopic: true,
      );

      if (mounted) {
        setState(() {
          if (summaryResult['success'] == true) {
            _summaryStats = summaryResult['data'] as SummaryStats;
          } else {
            _statsError = summaryResult['message'] as String? ?? 'Failed to load statistics';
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

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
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
          // Content (shared with profile screen)
          Flexible(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: UserProfileContent(
                  user: widget.viewedUser,
                  currentUser: widget.currentUser,
                  summaryStats: _summaryStats,
                  statsError: _statsError,
                  isRefreshingStats: _isLoadingStats,
                  isUploadingImage: false,
                  onImageTap: () {},
                  onRetryStats: _loadStatistics,
                  showSettingsButton: false,
                  showLogoutButton: false,
                  isReadOnly: true,
                  horizontalMargin: 0,
                  publicTopics: _topics,
                  isLoadingTopics: _isLoadingTopics,
                  onTopicUpdated: (_) => _loadTopics(),
                  usePublicEndpoint: true,
                  filterState: null,
                ),
              ),
            ),
          ),
        ],
      ),
        );
      },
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
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => UserProfileDrawer(
        viewedUser: viewedUser,
        currentUser: currentUser,
        scrollController: scrollController,
      ),
    ),
  );
}

