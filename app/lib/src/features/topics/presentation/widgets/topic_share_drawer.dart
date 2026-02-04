import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';

class TopicShareDrawer extends StatefulWidget {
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
  State<TopicShareDrawer> createState() => _TopicShareDrawerState();
}

class _TopicShareDrawerState extends State<TopicShareDrawer> {
  late Topic _currentTopic;
  List<SharedWithUser> _sharedWith = [];
  List<UserWithStats> _allUsers = [];
  bool _loadingSharedWith = true;
  bool _loadingUsers = true;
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
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadSharedWith() async {
    setState(() => _loadingSharedWith = true);
    final list = await TopicService.getTopicSharedWith(_currentTopic.id);
    if (mounted) {
      setState(() {
        _sharedWith = list;
        _loadingSharedWith = false;
      });
    }
  }

  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    final result = await UserService.getAllUsers();
    if (mounted) {
      if (result['success'] == true && result['users'] != null) {
        final users = result['users'] as List<UserWithStats>;
        setState(() {
          _allUsers = users;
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
    final sharedIds = _sharedWith.map((u) => u.id).toSet();
    return _allUsers
        .where((u) =>
            u.user.id != widget.currentUser.id &&
            !sharedIds.contains(u.user.id) &&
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
    setState(() => _unsharingUserId = user.id);
    final result = await TopicService.unshareTopic(_currentTopic.id, user.id);
    if (!mounted) return;
    setState(() => _unsharingUserId = null);
    if (result['success'] == true) {
      if (result['topic'] != null) {
        _currentTopic = result['topic'] as Topic;
        widget.onTopicUpdated?.call(_currentTopic);
      }
      await _loadSharedWith();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Access removed for ${_displayName(user)}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['error'] as String? ?? 'Failed to unshare'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _shareWith(UserWithStats userWithStats) async {
    setState(() => _sharingUserId = userWithStats.user.id);
    final result = await TopicService.shareTopic(
      _currentTopic.id,
      targetUserId: userWithStats.user.id,
    );
    if (!mounted) return;
    setState(() => _sharingUserId = null);
    if (result['success'] == true) {
      if (result['topic'] != null) {
        _currentTopic = result['topic'] as Topic;
        widget.onTopicUpdated?.call(_currentTopic);
      }
      await _loadSharedWith();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Shared with ${userWithStats.user.username}'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['error'] as String? ?? 'Failed to share'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text
        .split(' ')
        .map((word) => word.isEmpty
            ? word
            : word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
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
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 8.0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Share: ${_toTitleCase(_currentTopic.name)}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Shared with
                  Text(
                    'Shared with',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 6),
                  if (_loadingSharedWith)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.0),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (_sharedWith.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        'Not shared with anyone yet.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                      ),
                    )
                  else
                    ..._sharedWith.map((u) {
                      final isUnsharing = _unsharingUserId == u.id;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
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
                        trailing: isUnsharing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : IconButton(
                                icon: const Icon(Icons.person_remove_outlined, size: 20),
                                onPressed: () => _unshare(u),
                                tooltip: 'Remove access',
                                padding: EdgeInsets.zero,
                                constraints:
                                    const BoxConstraints(minWidth: 36, minHeight: 36),
                              ),
                      );
                    }),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Text(
                    'Share with',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    decoration: InputDecoration(
                      hintText: 'Search by name or username',
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    textCapitalization: TextCapitalization.none,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 8),
                  if (_loadingUsers)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.0),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else
                    ..._shareableUsers.map((u) {
                      final isSharing = _sharingUserId == u.user.id;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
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
                        title: Text(
                          _displayNameForUser(u.user),
                          style: Theme.of(context).textTheme.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: u.user.username != _displayNameForUser(u.user)
                            ? Text(
                                '@${u.user.username}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                overflow: TextOverflow.ellipsis,
                              )
                            : null,
                        trailing: isSharing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : IconButton(
                                icon: const Icon(Icons.person_add_outlined, size: 20),
                                onPressed: () => _shareWith(u),
                                tooltip: 'Share',
                                padding: EdgeInsets.zero,
                                constraints:
                                    const BoxConstraints(minWidth: 36, minHeight: 36),
                              ),
                      );
                    }),
                  if (!_loadingUsers && _shareableUsers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        _searchQuery.isEmpty
                            ? 'No other users to share with.'
                            : 'No users match your search.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

void showTopicShareDrawer({
  required BuildContext context,
  required Topic topic,
  required User currentUser,
  ValueChanged<Topic>? onTopicUpdated,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => TopicShareDrawer(
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: onTopicUpdated,
    ),
  );
}
