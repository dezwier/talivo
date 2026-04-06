part of 'filter_sheet.dart';

extension _FilterSheetStateTopics on _FilterSheetState {
  String _capitalizeWords(String text) {
    if (text.isEmpty) return text;
    return text.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }

  List<Topic> get _effectiveTopics => _topicsOverride ?? widget.topics;

  /// Keeps first occurrence per id so list rows never get duplicate [ValueKey]s.
  List<Topic> _dedupeTopicsById(List<Topic> topics) {
    final seen = <int>{};
    final out = <Topic>[];
    for (final t in topics) {
      if (seen.add(t.id)) out.add(t);
    }
    return out;
  }

  /// Display order: private with ≥1 share recipient, then private with none, then public.
  static int _topicIslandDisplayGroup(Topic t) {
    if (t.visibility == 'public') return 2;
    if (t.sharedWithUsersCount > 0) return 0;
    return 1;
  }

  /// Same notion as the count chip in the row: cards when provided, else public = subscribers,
  /// private shared = share-recipient count, else 0.
  int _topicRowSortCount(Topic t) {
    final cards = widget.topicCounts?[t.id];
    if (cards != null) return cards;
    if (t.visibility == 'public') return t.subscribedCount;
    if (t.sharedWithUsersCount > 0) return t.sharedWithUsersCount;
    return 0;
  }

  void _sortTopicsIslandDisplayOrder(List<Topic> list) {
    list.sort((a, b) {
      final ga = _topicIslandDisplayGroup(a);
      final gb = _topicIslandDisplayGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      final ca = _topicRowSortCount(a);
      final cb = _topicRowSortCount(b);
      if (ca != cb) return cb.compareTo(ca);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  Widget _buildTopicsFilter() {
    final topics = _dedupeTopicsById(_effectiveTopics);
    final userTopics = topics.where((topic) {
      if (widget.userId == null) return false;
      return topic.createdByUserId == widget.userId ||
          topic.userTopicOwner == true;
    }).toList();
    _sortTopicsIslandDisplayOrder(userTopics);
    final borrowedTopics = topics.where((topic) {
      if (widget.userId == null) return false;
      if (topic.userTopicOwner == true) return false;
      return topic.createdByUserId != widget.userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    _sortTopicsIslandDisplayOrder(borrowedTopics);
    final allTopicIds = topics.map((t) => t.id).toSet();

    if (widget.isLoadingTopics) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(AppLocalizations.of(context)!.navTopicIslands),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      );
    }
    if (allTopicIds.isEmpty &&
        (widget.countWithoutTopic == null || widget.countWithoutTopic! == 0)) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle(AppLocalizations.of(context)!.navTopicIslands),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 8.0),
              child: Text(
                AppLocalizations.of(context)!.filterNoTopicsAvailable,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
              ),
            ),
          ],
        ),
      );
    }

    final hasNoTopicChip =
        widget.countWithoutTopic != null && widget.countWithoutTopic! > 0;
    // Use [_mutateFilterState] only (no nested [StatefulBuilder]): the old
    // pattern mutated [_pendingTopicIds] on [_FilterSheetState] while only
    // scheduling the inner [StatefulBuilder] to rebuild, which could combine
    // badly with [_mutateFilterState] after modals and trigger "wrong build
    // scope" / framework assertions.
    final currentTopicIds =
        _pendingTopicIds ?? widget.filterState.selectedTopicIds;
    final noTopicOn = _pendingShowLemmasWithoutTopic ??
        widget.filterState.showLemmasWithoutTopic;
    final allTopicsSelected = allTopicIds.isNotEmpty &&
        allTopicIds.every((id) => currentTopicIds.contains(id));
    final currentUser =
        Provider.of<AuthProvider>(context, listen: false).currentUser;
    final allSelected = allTopicsSelected && (!hasNoTopicChip || noTopicOn);
    void selectOnlyTopic(int topicId) {
      _mutateFilterState(() {
        _pendingTopicIds = {topicId};
        _pendingShowLemmasWithoutTopic = false;
      });
      _afterPendingChanged();
    }

    final topicRows = <Widget>[
      ...userTopics.map((topic) {
        final isSelected = currentTopicIds.contains(topic.id);
        return _buildTopicFilterRow(
          key: ValueKey('topic_${topic.id}'),
          icon: topic.icon ?? '📚',
          title: _capitalizeWords(topic.name),
          count: widget.topicCounts?[topic.id] ??
              (topic.visibility == 'public' ? topic.subscribedCount : null),
          description: topic.description,
          isSelected: isSelected,
          trailingActions: _buildTopicOwnerActions(
            topic: topic,
            currentUser: currentUser,
          ),
          onTap: () {
            _mutateFilterState(() {
              final newSet = Set<int>.from(currentTopicIds);
              if (isSelected) {
                newSet.remove(topic.id);
              } else {
                newSet.add(topic.id);
              }
              _pendingTopicIds = newSet;
            });
            _afterPendingChanged();
          },
          onLongPress: () => selectOnlyTopic(topic.id),
        );
      }),
      ...borrowedTopics.map((topic) {
        final isSelected = currentTopicIds.contains(topic.id);
        return _buildTopicFilterRow(
          key: ValueKey('borrowed_topic_${topic.id}'),
          icon: topic.icon ?? '📚',
          title: _capitalizeWords(topic.name),
          count: widget.topicCounts?[topic.id] ??
              (topic.visibility == 'public' ? topic.subscribedCount : null),
          description: topic.description,
          isSelected: isSelected,
          trailingActions: _buildBorrowedTopicTrailing(
            topic: topic,
            currentUser: currentUser,
          ),
          onTap: () {
            _mutateFilterState(() {
              final newSet = Set<int>.from(currentTopicIds);
              if (isSelected) {
                newSet.remove(topic.id);
              } else {
                newSet.add(topic.id);
              }
              _pendingTopicIds = newSet;
            });
            _afterPendingChanged();
          },
          onLongPress: () => selectOnlyTopic(topic.id),
        );
      }),
      if (widget.countWithoutTopic != null && widget.countWithoutTopic! > 0)
        _buildTopicFilterRow(
          key: const ValueKey('filter_no_topic'),
          icon: '∅',
          title: AppLocalizations.of(context)!.filterNoTopicChip,
          count: widget.countWithoutTopic,
          isSelected: noTopicOn,
          onTap: () {
            _mutateFilterState(() {
              final current = _pendingShowLemmasWithoutTopic ??
                  widget.filterState.showLemmasWithoutTopic;
              _pendingShowLemmasWithoutTopic = !current;
            });
            _afterPendingChanged();
          },
        ),
      _buildCreateTopicRow(
        onTap: () async {
          await _openCreateTopicDrawerAndRefresh();
          if (mounted) _mutateFilterState(() {});
        },
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildSectionTitle(AppLocalizations.of(context)!.navTopicIslands),
              const Spacer(),
              _buildAllOnButton(
                allSelected: allSelected,
                onPressed: () {
                  _mutateFilterState(() {
                    final currentSet = Set<int>.from(currentTopicIds);
                    if (allSelected) {
                      currentSet.removeAll(allTopicIds);
                      _pendingTopicIds = currentSet;
                      if (hasNoTopicChip) {
                        _pendingShowLemmasWithoutTopic = false;
                      }
                    } else {
                      currentSet.addAll(allTopicIds);
                      _pendingTopicIds = currentSet;
                      if (hasNoTopicChip) {
                        _pendingShowLemmasWithoutTopic = true;
                      }
                    }
                  });
                  _afterPendingChanged();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Column(
            children: [
              for (var i = 0; i < topicRows.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 8,
                    endIndent: 8,
                  ),
                topicRows[i],
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openCreateTopicDrawerAndRefresh() async {
    final oldTopicIds = _effectiveTopics.map((topic) => topic.id).toSet();
    final currentTopicIds =
        Set<int>.from(_pendingTopicIds ?? widget.filterState.selectedTopicIds);
    final hadAllSelected = oldTopicIds.isNotEmpty &&
        oldTopicIds.every((id) => currentTopicIds.contains(id));
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    showCreateTopicDialog(
      context,
      isSubscriber: auth.currentUser?.isSubscriber ?? false,
      titleOverride: 'Add Topic Island',
      showPublicTopicIslandsSection: true,
      onTopicsChanged: () async {
        final oldTopicIds = _effectiveTopics.map((topic) => topic.id).toSet();
        final currentTopicIds = Set<int>.from(
            _pendingTopicIds ?? widget.filterState.selectedTopicIds);
        final hadAllSelected = oldTopicIds.isNotEmpty &&
            oldTopicIds.every((id) => currentTopicIds.contains(id));

        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        final refreshedTopics = List<Topic>.from(topicsProvider.topics);
        final refreshedIds = refreshedTopics.map((topic) => topic.id).toSet();
        final nextSelected = Set<int>.from(currentTopicIds)
          ..removeWhere((id) => !refreshedIds.contains(id));
        if (hadAllSelected) {
          nextSelected.addAll(refreshedIds);
        }
        _mutateFilterState(() {
          _topicsOverride = refreshedTopics;
          _pendingTopicIds = nextSelected;
        });
        _afterPendingChanged();
      },
      onOpenPremiumDrawer: () {
        Navigator.of(context).pop();
        showPremiumComparisonDrawer(context);
      },
      onTopicCreated: () async {
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        final refreshedTopics = List<Topic>.from(topicsProvider.topics);
        final refreshedIds = refreshedTopics.map((topic) => topic.id).toSet();
        _mutateFilterState(() {
          _topicsOverride = refreshedTopics;
          if (hadAllSelected) {
            _pendingTopicIds = currentTopicIds.union(refreshedIds);
          }
        });
        _afterPendingChanged();
      },
    );
  }

  /// +/− for borrowed topic islands: public follow/unfollow or private shared leave.
  Widget? _buildBorrowedTopicTrailing({
    required Topic topic,
    required User? currentUser,
  }) {
    if (currentUser == null) return null;
    if (topic.createdByUserId == currentUser.id ||
        topic.userTopicOwner == true) {
      return null;
    }

    if (topic.visibility == 'public') {
      return _FilterTopicSubscribeButton(
        topic: topic,
        onUpdated: _onTopicUpdatedFromAction,
      );
    }
    if (topic.visibility == 'private' &&
        topic.userShared == true &&
        topic.userTopicOwner != true) {
      return _FilterLeaveSharedButton(
        topic: topic,
        onUpdated: _onTopicUpdatedFromAction,
      );
    }
    return null;
  }

  Widget? _buildTopicOwnerActions({
    required Topic topic,
    required User? currentUser,
  }) {
    if (currentUser == null ||
        (topic.userTopicOwner != true &&
            topic.createdByUserId != currentUser.id)) {
      return null;
    }
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
    );
    final hasShareRecipients = topic.sharedWithUsersCount > 0;
    final shareIconColor = theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.light
          ? (hasShareRecipients ? 0.78 : 0.48)
          : (hasShareRecipients ? 0.9 : 0.58),
    );
    final showLeave = topic.visibility == 'private' &&
        topic.userShared == true &&
        topic.userTopicOwner == true;
    final showShare = topic.visibility == 'private' &&
        currentUser.isAdmin &&
        topic.createdByUserId == currentUser.id;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLeave) ...[
          _FilterLeaveSharedButton(
            topic: topic,
            onUpdated: _onTopicUpdatedFromAction,
          ),
          if (showShare) const SizedBox(width: 5),
        ],
        if (showShare)
          _buildCompactActionIcon(
            icon: hasShareRecipients
                ? Icons.share_rounded
                : Icons.share_outlined,
            color: shareIconColor,
            tooltip: AppLocalizations.of(context)!.topicsShareTopicTooltip,
            onTap: () {
              showTopicShareDrawer(
                context: context,
                topic: topic,
                currentUser: currentUser,
                onTopicUpdated: _onTopicUpdatedFromAction,
              );
            },
          ),
        if (showLeave && !showShare) const SizedBox(width: 3),
        if (showShare) const SizedBox(width: 5),
        _buildCompactActionIcon(
          icon: Icons.settings,
          color: iconColor,
          tooltip: AppLocalizations.of(context)!.topicsTopicSettingsTooltip,
          onTap: () {
            _openTopicEditDrawer(topic: topic, currentUser: currentUser);
          },
        ),
      ],
    );
  }

  Future<void> _openTopicEditDrawer({
    required Topic topic,
    required User currentUser,
  }) async {
    _previewDebounceTimer?.cancel();
    _topicIslandEditRouteOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => _TopicIslandEditBottomSheet(
          topic: topic,
          currentUser: currentUser,
          filterSheetContext: context,
          onTopicUpdated: _onTopicUpdatedFromAction,
          onDeleteSuccess: () async {
            await _refreshTopicsFromProvider();
            if (!mounted) return;
            _mutateFilterState(() {
              _pendingTopicIds?.remove(topic.id);
            });
            if (mounted) {
              AppSnackbar.showSuccess(context,
                  AppLocalizations.of(context)!.topicsTopicDeletedSuccess);
            }
          },
        ),
      );
    } finally {
      if (mounted) {
        _topicIslandEditRouteOpen = false;
        _schedulePreview();
      }
    }
  }

  void _onTopicUpdatedFromAction(Topic updatedTopic) {
    final base = List<Topic>.from(_effectiveTopics);
    final idx = base.indexWhere((t) => t.id == updatedTopic.id);
    if (idx != -1) {
      base[idx] = updatedTopic;
      _mutateFilterState(() {
        _topicsOverride = base;
      });
    }
    // Run refresh after this frame so [notifyListeners] + second setState do not
    // interleave with the optimistic update in a way that confuses layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshTopicsFromProvider().then((_) {
        if (!mounted) return;
        _schedulePreview();
      }));
    });
  }

  Future<void> _refreshTopicsFromProvider() async {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    await topicsProvider.refresh();
    if (!mounted) return;
    _mutateFilterState(() {
      _topicsOverride = List<Topic>.from(topicsProvider.topics);
    });
  }
}

/// Topic edit modal content: owns [TextEditingController]s so [dispose] runs in
/// lockstep with route removal (fixes "used after disposed" when parent disposed
/// controllers after [showModalBottomSheet] returned — see debug logs H7 vs errors).
class _TopicIslandEditBottomSheet extends StatefulWidget {
  const _TopicIslandEditBottomSheet({
    required this.topic,
    required this.currentUser,
    required this.filterSheetContext,
    required this.onTopicUpdated,
    required this.onDeleteSuccess,
  });

  final Topic topic;
  final User currentUser;
  final BuildContext filterSheetContext;
  final void Function(Topic updatedTopic) onTopicUpdated;
  final Future<void> Function() onDeleteSuccess;

  @override
  State<_TopicIslandEditBottomSheet> createState() =>
      _TopicIslandEditBottomSheetState();
}

class _TopicIslandEditBottomSheetState
    extends State<_TopicIslandEditBottomSheet> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _iconController;
  late ValueNotifier<String?> _visibilityNotifier;
  bool _isUpdating = false;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.topic.name);
    _descriptionController =
        TextEditingController(text: widget.topic.description ?? '');
    _iconController = TextEditingController(text: widget.topic.icon ?? '');
    _visibilityNotifier = ValueNotifier<String?>(widget.topic.visibility);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _iconController.dispose();
    _visibilityNotifier.dispose();
    super.dispose();
  }

  Future<void> _handleSave(
      BuildContext sheetContext, String? newVisibility) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      AppSnackbar.showError(
          widget.filterSheetContext,
          AppLocalizations.of(widget.filterSheetContext)!
              .commonPleaseEnterTitle);
      return;
    }

    final normalizedVisibility = newVisibility ?? widget.topic.visibility;
    final subscribedCount = widget.topic.subscribedCount;
    bool proceed = true;
    if (normalizedVisibility == 'public' &&
        widget.topic.visibility == 'private') {
      proceed = await showDialog<bool>(
            context: sheetContext,
            builder: (ctx) {
              final l10n = AppLocalizations.of(ctx)!;
              return AlertDialog(
                title: Text(l10n.topicsMakeTopicPublicTitle),
                content: Text(l10n.topicsMakeTopicPublicConfirmMessage),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text(l10n.commonCancelButton),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(l10n.commonContinueButton),
                  ),
                ],
              );
            },
          ) ??
          false;
    } else if (normalizedVisibility == 'private' &&
        widget.topic.visibility == 'public' &&
        subscribedCount > 0) {
      proceed = await showDialog<bool>(
            context: sheetContext,
            builder: (ctx) {
              final l10n = AppLocalizations.of(ctx)!;
              return AlertDialog(
                title: Text(l10n.topicsMakeTopicPrivateTitle),
                content: Text(l10n
                    .topicsMakeTopicPrivateMessage(subscribedCount.toString())),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text(l10n.commonCancelButton),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(l10n.commonContinueButton),
                  ),
                ],
              );
            },
          ) ??
          false;
    }
    if (!proceed || !widget.filterSheetContext.mounted) return;

    final iconTrimmed = _iconController.text.trim();
    final topicsProvider =
        Provider.of<TopicsProvider>(widget.filterSheetContext, listen: false);
    final ownTopics = topicsProvider.topics
        .where((t) =>
            t.createdByUserId == widget.currentUser.id ||
            t.userTopicOwner == true)
        .toList();
    if (iconTrimmed.isNotEmpty &&
        topicIconAlreadyUsed(ownTopics, iconTrimmed,
            excludeTopicId: widget.topic.id)) {
      AppSnackbar.showError(widget.filterSheetContext,
          duplicateTopicIconErrorMessage(iconTrimmed));
      return;
    }

    setState(() => _isUpdating = true);
    final result = await TopicService.updateTopic(
      widget.topic.id,
      name: title,
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      icon: iconTrimmed.isNotEmpty ? iconTrimmed : null,
      visibility: normalizedVisibility,
    );
    if (!widget.filterSheetContext.mounted) return;

    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      if (widget.filterSheetContext.mounted) {
        Navigator.of(sheetContext).pop();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!widget.filterSheetContext.mounted) return;
        widget.onTopicUpdated(updatedTopic);
        if (widget.filterSheetContext.mounted) {
          AppSnackbar.showSuccess(
              widget.filterSheetContext,
              AppLocalizations.of(widget.filterSheetContext)!
                  .topicsTopicUpdatedSuccess);
        }
      });
    } else {
      setState(() => _isUpdating = false);
      final errorMessage = result['error'] as String? ??
          AppLocalizations.of(widget.filterSheetContext)!
              .topicsTopicUpdateFailed;
      AppSnackbar.showError(widget.filterSheetContext, errorMessage);
    }
  }

  Future<void> _handleDelete(BuildContext sheetContext) async {
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (ctx) {
        final l10n = AppLocalizations.of(ctx)!;
        return AlertDialog(
          title: Text(l10n.topicsDeleteTopicConfirmTitle),
          content: Text(l10n.topicsDeleteTopicConfirmMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.commonCancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(ctx).colorScheme.error,
              ),
              child: Text(l10n.commonDeleteButton),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !widget.filterSheetContext.mounted) return;

    setState(() => _isDeleting = true);
    final result = await TopicService.deleteTopic(widget.topic.id);
    if (!widget.filterSheetContext.mounted) return;

    if (result['success'] == true) {
      if (mounted) Navigator.of(sheetContext).pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!widget.filterSheetContext.mounted) return;
        unawaited(widget.onDeleteSuccess());
      });
    } else {
      setState(() => _isDeleting = false);
      final errorMessage = result['error'] as String? ??
          AppLocalizations.of(widget.filterSheetContext)!
              .topicsTopicDeleteFailed;
      AppSnackbar.showError(widget.filterSheetContext, errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TopicEditSheet(
      titleController: _titleController,
      descriptionController: _descriptionController,
      iconController: _iconController,
      initialVisibility: widget.topic.visibility,
      visibilityNotifier: _visibilityNotifier,
      isUpdating: _isUpdating,
      isDeleting: _isDeleting,
      onSave: _handleSave,
      onDelete: _handleDelete,
      onClose: () => Navigator.of(context).pop(),
      canSetPublic: widget.currentUser.isAdmin,
    );
  }
}

class _FilterTopicSubscribeButton extends StatefulWidget {
  final Topic topic;
  final void Function(Topic updated) onUpdated;

  const _FilterTopicSubscribeButton({
    required this.topic,
    required this.onUpdated,
  });

  @override
  State<_FilterTopicSubscribeButton> createState() =>
      _FilterTopicSubscribeButtonState();
}

class _FilterTopicSubscribeButtonState
    extends State<_FilterTopicSubscribeButton> {
  late Topic _topic;
  bool _isSubscribing = false;

  @override
  void initState() {
    super.initState();
    _topic = widget.topic;
  }

  @override
  void didUpdateWidget(covariant _FilterTopicSubscribeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.id != widget.topic.id ||
        oldWidget.topic.userSubscribed != widget.topic.userSubscribed ||
        oldWidget.topic.subscribedCount != widget.topic.subscribedCount) {
      _topic = widget.topic;
    }
  }

  Future<void> _handleSubscribe() async {
    if (_isSubscribing) return;
    final unsubscribing = _topic.userSubscribed == true;
    if (unsubscribing) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
    }
    setState(() => _isSubscribing = true);
    try {
      final result = await TopicService.subscribeTopic(_topic.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _topic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onUpdated(updatedTopic);
      } else {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(
          context,
          result['error'] as String? ??
              AppLocalizations.of(context)!.topicsFollowUpdateFailed,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TopicSubscribeIconButton(
      userSubscribed: _topic.userSubscribed == true,
      isSubscribing: _isSubscribing,
      onPressed: _handleSubscribe,
    );
  }
}

String _topicCreatorDisplayNameForConfirm(Topic topic) {
  final u = topic.createdByUser;
  if (u?.fullName != null && u!.fullName!.trim().isNotEmpty) {
    return u.fullName!.trim();
  }
  return topic.createdByUsername ?? '?';
}

class _FilterLeaveSharedButton extends StatefulWidget {
  final Topic topic;
  final void Function(Topic updated) onUpdated;

  const _FilterLeaveSharedButton({
    required this.topic,
    required this.onUpdated,
  });

  @override
  State<_FilterLeaveSharedButton> createState() =>
      _FilterLeaveSharedButtonState();
}

class _FilterLeaveSharedButtonState extends State<_FilterLeaveSharedButton> {
  late Topic _topic;
  bool _isLeaving = false;

  @override
  void initState() {
    super.initState();
    _topic = widget.topic;
  }

  @override
  void didUpdateWidget(covariant _FilterLeaveSharedButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.id != widget.topic.id ||
        oldWidget.topic.userShared != widget.topic.userShared) {
      _topic = widget.topic;
    }
  }

  Future<void> _handleLeave() async {
    if (_isLeaving) return;
    final displayName = _topicCreatorDisplayNameForConfirm(_topic);
    final ok = await showTopicIslandRemoveSharedConfirm(
      context,
      creatorDisplayName: displayName,
    );
    if (!ok || !mounted) return;
    setState(() => _isLeaving = true);
    try {
      final result = await TopicService.leaveSharedTopic(_topic.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _topic = updatedTopic;
          _isLeaving = false;
        });
        widget.onUpdated(updatedTopic);
      } else {
        setState(() => _isLeaving = false);
        AppSnackbar.showError(
          context,
          result['error'] as String? ??
              AppLocalizations.of(context)!.topicsFollowUpdateFailed,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLeaving = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TopicSubscribeIconButton(
      userSubscribed: true,
      isSubscribing: _isLeaving,
      onPressed: _handleLeave,
    );
  }
}
