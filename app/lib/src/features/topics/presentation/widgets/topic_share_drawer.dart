import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_island_remove_confirm_dialog.dart';

/// Inline share section: "Shared with" list + "Share with" search and user list.
/// Can be embedded in the edit-topic sheet or used inside [TopicShareDrawer].
class TopicShareContent extends StatefulWidget {
  final Topic topic;
  final User currentUser;
  final ValueChanged<Topic>? onTopicUpdated;

  const TopicShareContent({
    super.key,
    required this.topic,
    required this.currentUser,
    this.onTopicUpdated,
  });

  @override
  State<TopicShareContent> createState() => _TopicShareContentState();
}

class _TopicShareContentState extends State<TopicShareContent> {
  late Topic _currentTopic;
  List<SharedWithUser> _sharedWith = [];
  List<UserWithStats> _allUsers = [];
  bool _loadingSharedWith = true;
  bool _loadingUsers = true;
  Set<int> _friendIds = <int>{};
  String _searchQuery = '';
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  int? _unsharingUserId;
  int? _sharingUserId;

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
    _loadSharedWith();
    _loadUsers();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void didUpdateWidget(TopicShareContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.id != widget.topic.id) {
      _currentTopic = widget.topic;
      _loadSharedWith();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadSharedWith({bool showLoadingState = true}) async {
    if (showLoadingState && mounted) {
      setState(() => _loadingSharedWith = true);
    }
    final list = await TopicService.getTopicSharedWith(_currentTopic.id);
    if (mounted) {
      setState(() {
        _sharedWith = list;
        _loadingSharedWith = false;
      });
    }
  }

  Future<void> _loadUsers() async {
    Set<int> friendIds = <int>{};
    try {
      friendIds = await UserRelationshipService.fetchMyFriendIds();
    } catch (_) {
      friendIds = <int>{};
    }
    final result = await UserService.getAllUsers();
    if (mounted) {
      if (result['success'] == true && result['users'] != null) {
        final users = result['users'] as List<UserWithStats>;
        setState(() {
          _allUsers = users;
          _friendIds = friendIds;
          _loadingUsers = false;
        });
      } else {
        setState(() => _loadingUsers = false);
      }
    }
  }

  bool _userMatchesSearch(UserWithStats u) {
    if (_searchQuery.isEmpty) return true;
    final username = u.user.username.toLowerCase();
    final fullName = (u.user.fullName ?? '').toLowerCase();
    return username.contains(_searchQuery) || fullName.contains(_searchQuery);
  }

  List<UserWithStats> get _shareableUsers {
    final activeShareIds = _sharedWith
        .where((u) => u.shareStatus == 'pending' || u.shareStatus == 'accepted')
        .map((u) => u.id)
        .toSet();
    return _allUsers
        .where((u) =>
            u.user.id != widget.currentUser.id &&
            _friendIds.contains(u.user.id) &&
            !activeShareIds.contains(u.user.id) &&
            _userMatchesSearch(u))
        .toList();
  }

  String _displayName(SharedWithUser u) {
    if (u.fullName != null && u.fullName!.trim().isNotEmpty) {
      return u.fullName!.trim();
    }
    return u.username;
  }

  String _displayNameForUser(User u) {
    if (u.fullName != null && u.fullName!.trim().isNotEmpty) {
      return u.fullName!.trim();
    }
    return u.username;
  }

  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final clean = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$clean';
  }

  Future<void> _unshare(SharedWithUser user) async {
    final ok = await showTopicUnshareUserConfirm(
      context,
      userDisplayName: _displayName(user),
    );
    if (!ok || !mounted) return;
    setState(() => _unsharingUserId = user.id);
    final result = await TopicService.unshareTopic(_currentTopic.id, user.id);
    if (!mounted) return;
    setState(() => _unsharingUserId = null);
    if (result['success'] == true) {
      if (result['topic'] != null) {
        _currentTopic = result['topic'] as Topic;
        widget.onTopicUpdated?.call(_currentTopic);
      }
      await _loadSharedWith(showLoadingState: false);
      if (mounted) {
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.topicsAccessRemovedFor(_displayName(user)));
      }
    } else {
      AppSnackbar.showError(context, result['error'] as String? ?? AppLocalizations.of(context)!.topicsFailedToUnshare);
    }
  }

  Future<void> _cancelRequest(SharedWithUser user) async {
    final ok = await showTopicCancelShareRequestConfirm(
      context,
      userDisplayName: _displayName(user),
    );
    if (!ok || !mounted) return;
    setState(() => _unsharingUserId = user.id);
    final result = await TopicService.cancelShareRequest(_currentTopic.id, user.id);
    if (!mounted) return;
    setState(() => _unsharingUserId = null);
    if (result['success'] == true) {
      if (result['topic'] != null) {
        _currentTopic = result['topic'] as Topic;
        widget.onTopicUpdated?.call(_currentTopic);
      }
      await _loadSharedWith(showLoadingState: false);
      if (mounted) {
        AppSnackbar.showSuccess(context, 'Sharing request cancelled');
      }
    } else {
      AppSnackbar.showError(context, result['error'] as String? ?? 'Failed to cancel request');
    }
  }

  Future<void> _openChangeRole(SharedWithUser user) async {
    final displayName = _displayName(user);
    final changed = await showTopicShareChangeRole(
      context,
      displayName: displayName,
      topicId: _currentTopic.id,
      targetUserId: user.id,
      initialIsCoOwner: user.isCoOwner,
      onTopicUpdated: widget.onTopicUpdated,
    );
    if (mounted && changed == true) {
      await _loadSharedWith(showLoadingState: false);
    }
  }

  Future<void> _shareWith(UserWithStats userWithStats) async {
    final displayName = _displayNameForUser(userWithStats.user);
    final role = await showTopicShareRoleConfirm(
      context,
      displayName: displayName,
    );
    if (!mounted || role == null) return;

    setState(() => _sharingUserId = userWithStats.user.id);
    final result = await TopicService.shareTopic(
      _currentTopic.id,
      targetUserId: userWithStats.user.id,
      isCoOwner: role,
    );
    if (!mounted) return;
    setState(() => _sharingUserId = null);
    if (result['success'] == true) {
      if (result['topic'] != null) {
        _currentTopic = result['topic'] as Topic;
        widget.onTopicUpdated?.call(_currentTopic);
      }
      await _loadSharedWith(showLoadingState: false);
      if (mounted) {
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.topicsSharedWithUser(userWithStats.user.username));
      }
    } else {
      AppSnackbar.showError(context, result['error'] as String? ?? AppLocalizations.of(context)!.topicsFailedToShare);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppLocalizations.of(context)!.topicsSharedWith,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 6),
        if (!_loadingSharedWith && _sharedWith.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Text(
              AppLocalizations.of(context)!.topicsNotSharedWithAnyone,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
          )
        else if (!_loadingSharedWith)
          ..._sharedWith.map((u) {
            final isUnsharing = _unsharingUserId == u.id;
            return ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                backgroundImage: _getImageUrl(u.imageUrl) != null
                    ? NetworkImage(_getImageUrl(u.imageUrl)!)
                    : null,
                child: _getImageUrl(u.imageUrl) != null
                    ? null
                    : Text(
                        u.username.isNotEmpty
                            ? u.username[0].toUpperCase()
                            : '?',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
              ),
              title: Text(
                _displayName(u),
                style: Theme.of(context).textTheme.bodyMedium,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      u.shareStatus == 'pending'
                          ? Icons.schedule
                          : u.isCoOwner
                          ? Icons.manage_accounts_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                    ),
                    tooltip: AppLocalizations.of(context)!
                        .topicsShareChangeRoleIconTooltip,
                    onPressed: isUnsharing || u.shareStatus == 'pending'
                        ? null
                        : () => _openChangeRole(u),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      size: 20,
                    ),
                    onPressed: isUnsharing
                        ? null
                        : () => (u.shareStatus == 'pending'
                            ? _cancelRequest(u)
                            : (u.shareStatus == 'accepted'
                                ? _unshare(u)
                                : null)),
                    tooltip: u.shareStatus == 'pending'
                        ? 'Cancel request'
                        : AppLocalizations.of(context)!.topicsRemoveAccessTooltip,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.topicsShareWith,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 170,
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                style: Theme.of(context).textTheme.bodySmall,
                decoration: InputDecoration(
                  hintText: 'Search',
                  isDense: true,
                  isCollapsed: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  filled: true,
                  fillColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                textCapitalization: TextCapitalization.none,
                autocorrect: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!_loadingUsers)
          ..._shareableUsers.map((u) {
            final isSharing = _sharingUserId == u.user.id;
            final displayName = _displayNameForUser(u.user);
            final showUsername = u.user.username != displayName;
            return ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 14,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                backgroundImage: _getImageUrl(u.user.imageUrl) != null
                    ? NetworkImage(_getImageUrl(u.user.imageUrl)!)
                    : null,
                child: _getImageUrl(u.user.imageUrl) != null
                    ? null
                    : Text(
                        u.user.username.isNotEmpty
                            ? u.user.username[0].toUpperCase()
                            : '?',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
              ),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: Theme.of(context).textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showUsername) ...[
                    const SizedBox(height: 1),
                    Text(
                      '@${u.user.username}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
              trailing: IconButton(
                icon: const Icon(Icons.send_outlined, size: 20),
                onPressed: isSharing ? null : () => _shareWith(u),
                tooltip: AppLocalizations.of(context)!.topicsShareTooltip,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
            );
          }),
        if (!_loadingUsers && _shareableUsers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: Text(
              _searchQuery.isEmpty
                  ? 'No friends available to share with.'
                  : AppLocalizations.of(context)!.topicsNoUsersMatchSearch,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
          ),
      ],
    );
  }
}

class TopicShareDrawer extends StatelessWidget {
  final Topic topic;
  final User currentUser;
  final ValueChanged<Topic>? onTopicUpdated;

  const TopicShareDrawer({
    super.key,
    required this.topic,
    required this.currentUser,
    this.onTopicUpdated,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Text(
                topic.icon ?? '📚',
                style: const TextStyle(fontSize: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${AppLocalizations.of(context)!.topicsShareTopicIslandTitle} ${topic.name}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.25),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16.0, 16, 16.0, 24.0),
            child: TopicShareContent(
              topic: topic,
              currentUser: currentUser,
              onTopicUpdated: onTopicUpdated,
            ),
          ),
        ),
      ],
    );
  }
}

void showTopicShareDrawer({
  required BuildContext context,
  required Topic topic,
  required User currentUser,
  ValueChanged<Topic>? onTopicUpdated,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          height: MediaQuery.of(sheetContext).size.height * 0.9,
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: TopicShareDrawer(
            topic: topic,
            currentUser: currentUser,
            onTopicUpdated: onTopicUpdated,
          ),
        ),
      );
    },
  );
}
