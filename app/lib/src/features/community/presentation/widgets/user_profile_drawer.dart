import 'package:flutter/material.dart';
import 'package:lfd_social/lfd_social.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/data/trophy_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/user_profile_content.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/user_report_drawer.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/features/shared/data/cefr_progress_service.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_colors.dart';

class UserProfileDrawer extends StatefulWidget {
  final User viewedUser;
  final User currentUser; // Current logged-in user (for API calls)
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;
  final bool showFriendRequestActions;

  const UserProfileDrawer({
    super.key,
    required this.viewedUser,
    required this.currentUser,
    this.scrollController,
    this.showFriendRequestActions = false,
  });

  @override
  State<UserProfileDrawer> createState() => _UserProfileDrawerState();
}

class _UserProfileDrawerState extends State<UserProfileDrawer> {
  SummaryStats? _summaryStats;
  CefrProgress? _cefrProgress;
  bool _isLoadingCefrProgress = true;
  bool _isLoadingStats = true;
  bool _isLoadingTrophies = true;
  String? _statsError;
  List<Trophy> _trophies = [];
  late final RelationshipController _relationship = RelationshipController(
    api: UserRelationshipService.api,
    userId: widget.viewedUser.id,
    userName: '@${widget.viewedUser.username}',
    describeError: (e) => e is ApiException && e.message.isNotEmpty ? e.message : e.toString(),
    onMessage: (context, message, isError) {
      if (isError) {
        AppSnackbar.showError(context, message);
      } else {
        AppSnackbar.showSuccess(context, message);
      }
    },
  );

  @override
  void initState() {
    super.initState();
    _relationship.addListener(_onRelationshipChanged);
    _loadData();
  }

  @override
  void dispose() {
    _relationship.removeListener(_onRelationshipChanged);
    _relationship.dispose();
    super.dispose();
  }

  void _onRelationshipChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadStatistics(),
      _loadCefrProgress(),
      _loadTrophies(),
      _relationship.load(),
    ]);
  }

  Future<void> _loadCefrProgress() async {
    try {
      final progress = await CefrProgressService.getProgressForUser(
        widget.viewedUser.id,
      );
      if (!mounted) return;
      setState(() {
        _cefrProgress = progress;
        _isLoadingCefrProgress = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Non-fatal: the tracks render at zero rather than blocking the drawer.
      setState(() => _isLoadingCefrProgress = false);
    }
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

  Future<void> _loadTrophies() async {
    setState(() {
      _isLoadingTrophies = true;
    });

    try {
      final list = await TrophyService.getTrophiesForUser(widget.viewedUser.id);
      if (mounted) {
        setState(() {
          _trophies = list;
          _isLoadingTrophies = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _trophies = [];
          _isLoadingTrophies = false;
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
                child: Column(
                  children: [
                    if (_relationship.showRequestBar(whileLoading: widget.showFriendRequestActions) &&
                        widget.showFriendRequestActions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FriendRequestBar(
                          controller: _relationship,
                          onDeclined: () => Navigator.of(context).pop(),
                        ),
                      ),
                    UserProfileContent(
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
                      trophies: _trophies,
                      isLoadingTrophies: _isLoadingTrophies,
                      usePublicEndpoint: true,
                      filterState: null,
                      cefrProgress: _cefrProgress,
                      isLoadingCefrProgress: _isLoadingCefrProgress,
                      onAddFriendTap: () => _relationship.primary(context),
                      onAddFriendDisabledTap: _relationship.hasPrimary ? () => _relationship.primary(context) : null,
                      isAddFriendDisabled: _relationship.busy ||
                          (_relationship.relationship?.isBlocked ?? false) ||
                          (_relationship.relationship?.isOutgoingRequest ?? false),
                      addFriendIcon: _relationship.icon,
                      onReportUserTap: () => showUserReportDrawer(
                        context,
                        targetUser: widget.viewedUser,
                        onClose: (blockedUser) {
                          if (!blockedUser || !mounted) return;
                          _relationship.set(Relationship(
                            targetUserId: widget.viewedUser.id,
                            type: 'blocked',
                            actionUserId: widget.currentUser.id,
                          ));
                        },
                      ),
                    ),
                  ],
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
  bool showFriendRequestActions = false,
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
        showFriendRequestActions: showFriendRequestActions,
      ),
    ),
  );
}
