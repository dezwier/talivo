import 'package:flutter/material.dart';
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
  bool _friendBusy = false;
  UserRelationshipState? _relationship;
  bool _friendDecisionBusy = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadStatistics(),
      _loadCefrProgress(),
      _loadTrophies(),
      _loadRelationship(),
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

  Future<void> _loadRelationship() async {
    try {
      final rel = await UserRelationshipService.fetch(widget.viewedUser.id);
      if (!mounted) return;
      setState(() {
        _relationship = rel;
      });
    } catch (_) {
      // Non-fatal for drawer rendering.
    }
  }

  bool get _isBlockedByViewedUser {
    final rel = _relationship;
    if (rel == null) return false;
    return rel.relationshipType == 'blocked' && rel.actionUserId == widget.viewedUser.id;
  }

  bool get _isBlockedRelation {
    final rel = _relationship;
    return rel != null && rel.relationshipType == 'blocked';
  }

  bool get _isBlockedByCurrentUser {
    final rel = _relationship;
    return rel != null &&
        rel.relationshipType == 'blocked' &&
        rel.actionUserId == widget.currentUser.id;
  }

  bool get _isOutgoingFriendPending {
    final rel = _relationship;
    if (rel == null) return false;
    return rel.relationshipType == 'friend_pending' &&
        rel.actionUserId == widget.currentUser.id;
  }

  bool get _isFriends {
    final rel = _relationship;
    return rel != null && rel.relationshipType == 'friend';
  }

  Future<void> _handlePendingAddFriendTap() async {
    if (!_isOutgoingFriendPending || _friendBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cancel friend request?'),
            content: Text(
              'Cancel pending friend request to @${widget.viewedUser.username}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Cancel request'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() => _friendBusy = true);
    try {
      final rel = await UserRelationshipService.cancelFriendRequest(
        widget.viewedUser.id,
      );
      if (!mounted) return;
      setState(() => _relationship = rel);
      AppSnackbar.showSuccess(context, 'Friend request cancelled');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _friendBusy = false);
    }
  }

  Future<void> _handleDefriendTap() async {
    if (!_isFriends || _friendBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Remove friend?'),
            content: Text(
              'Remove @${widget.viewedUser.username} from your friends?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Remove'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() => _friendBusy = true);
    try {
      final rel = await UserRelationshipService.removeFriend(widget.viewedUser.id);
      if (!mounted) return;
      setState(() => _relationship = rel);
      AppSnackbar.showSuccess(context, 'Friend removed');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _friendBusy = false);
    }
  }

  Future<void> _handleBlockedIconTap() async {
    if (!_isBlockedByCurrentUser || _friendBusy) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Unblock user?'),
            content: Text(
              'Unblock @${widget.viewedUser.username}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Keep blocked'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Unblock'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() => _friendBusy = true);
    try {
      final rel = await UserRelationshipService.unblockUser(widget.viewedUser.id);
      if (!mounted) return;
      setState(() => _relationship = rel);
      AppSnackbar.showSuccess(context, 'User unblocked');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _friendBusy = false);
    }
  }

  bool get _showIncomingFriendRequestActions {
    if (!widget.showFriendRequestActions) return false;
    final rel = _relationship;
    if (rel == null) return true;
    return rel.relationshipType == 'friend_pending' &&
        rel.actionUserId == widget.viewedUser.id;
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
                    if (_showIncomingFriendRequestActions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _friendDecisionBusy
                                    ? null
                                    : () async {
                                        setState(() => _friendDecisionBusy = true);
                                        try {
                                          final rel = await UserRelationshipService.rejectFriendRequest(widget.viewedUser.id);
                                          if (!context.mounted) return;
                                          setState(() => _relationship = rel);
                                          AppSnackbar.showSuccess(context, 'Friend request declined');
                                          Navigator.of(context).pop();
                                        } catch (e) {
                                          if (!context.mounted) return;
                                          AppSnackbar.showError(context, e.toString());
                                        } finally {
                                          if (mounted) setState(() => _friendDecisionBusy = false);
                                        }
                                      },
                                child: const Text('Decline'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: _friendDecisionBusy
                                    ? null
                                    : () async {
                                        setState(() => _friendDecisionBusy = true);
                                        try {
                                          final rel = await UserRelationshipService.acceptFriendRequest(widget.viewedUser.id);
                                          if (!context.mounted) return;
                                          setState(() => _relationship = rel);
                                          AppSnackbar.showSuccess(context, 'Friend request accepted');
                                        } catch (e) {
                                          if (!context.mounted) return;
                                          AppSnackbar.showError(context, e.toString());
                                        } finally {
                                          if (mounted) setState(() => _friendDecisionBusy = false);
                                        }
                                      },
                                child: const Text('Accept'),
                              ),
                            ),
                          ],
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
                      onAddFriendTap: () async {
                        if (_isFriends) {
                          await _handleDefriendTap();
                          return;
                        }
                        if (_friendBusy || _isBlockedByViewedUser) return;
                        final messengerContext = context;
                        setState(() => _friendBusy = true);
                        try {
                          final rel = await UserRelationshipService.sendFriendRequest(widget.viewedUser.id);
                          if (!messengerContext.mounted) return;
                          setState(() {
                            _relationship = rel;
                          });
                          AppSnackbar.showSuccess(messengerContext, 'Friend request sent');
                        } catch (e) {
                          if (!messengerContext.mounted) return;
                          AppSnackbar.showError(messengerContext, e.toString());
                        } finally {
                          if (mounted) setState(() => _friendBusy = false);
                        }
                      },
                      onAddFriendDisabledTap:
                          _isBlockedByCurrentUser
                              ? _handleBlockedIconTap
                              : _isOutgoingFriendPending
                                  ? _handlePendingAddFriendTap
                                  : null,
                      isAddFriendDisabled:
                          _friendBusy || _isBlockedRelation || _isOutgoingFriendPending,
                      addFriendIcon: _isBlockedRelation
                          ? Icons.person_off_outlined
                          : _isFriends
                              ? Icons.person_remove_alt_1_outlined
                              : Icons.person_add_alt_1_outlined,
                      onReportUserTap: () => showUserReportDrawer(
                        context,
                        targetUser: widget.viewedUser,
                        onClose: (blockedUser) {
                          if (!blockedUser || !mounted) return;
                          setState(() {
                            _relationship = UserRelationshipState(
                              targetUserId: widget.viewedUser.id,
                              relationshipType: 'blocked',
                              actionUserId: widget.currentUser.id,
                            );
                          });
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
