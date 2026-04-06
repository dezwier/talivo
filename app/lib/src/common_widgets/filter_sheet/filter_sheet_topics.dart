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

  Widget _buildTopicsFilter() {
    final topics = _effectiveTopics;
    final userTopics = topics.where((topic) {
      if (widget.userId == null) return false;
      return topic.createdByUserId == widget.userId ||
          topic.userTopicOwner == true;
    }).toList();
    final borrowedTopics = topics.where((topic) {
      if (widget.userId == null) return false;
      if (topic.userTopicOwner == true) return false;
      return topic.createdByUserId != widget.userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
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
    return StatefulBuilder(builder: (context, setMenuState) {
      final currentTopicIds =
          _pendingTopicIds ?? widget.filterState.selectedTopicIds;
      final noTopicOn = _pendingShowLemmasWithoutTopic ??
          widget.filterState.showLemmasWithoutTopic;
      final allTopicsSelected = allTopicIds.isNotEmpty &&
          allTopicIds.every((id) => currentTopicIds.contains(id));
      final currentUser =
          Provider.of<AuthProvider>(context, listen: false).currentUser;
      // "All on" = all topic chips + No topic chip (when present)
      final allSelected = allTopicsSelected && (!hasNoTopicChip || noTopicOn);
      void selectOnlyTopic(int topicId) {
        setMenuState(() {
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
              setMenuState: setMenuState,
            ),
            onTap: () {
              setMenuState(() {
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
              setMenuState: setMenuState,
            ),
            onTap: () {
              setMenuState(() {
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
              setMenuState(() {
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
            if (mounted) setMenuState(() {});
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
                _buildSectionTitle(
                    AppLocalizations.of(context)!.navTopicIslands),
                const Spacer(),
                _buildAllOnButton(
                  allSelected: allSelected,
                  onPressed: () {
                    setMenuState(() {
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
    });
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
    required void Function(void Function()) setMenuState,
  }) {
    if (currentUser == null) return null;
    if (topic.createdByUserId == currentUser.id ||
        topic.userTopicOwner == true) {
      return null;
    }

    if (topic.visibility == 'public') {
      return _FilterTopicSubscribeButton(
        topic: topic,
        onUpdated: (updated) {
          _onTopicUpdatedFromAction(updated);
          setMenuState(() {});
        },
      );
    }
    if (topic.visibility == 'private' &&
        topic.userShared == true &&
        topic.userTopicOwner != true) {
      return _FilterLeaveSharedButton(
        topic: topic,
        onUpdated: (updated) {
          _onTopicUpdatedFromAction(updated);
          setMenuState(() {});
        },
      );
    }
    return null;
  }

  Widget? _buildTopicOwnerActions({
    required Topic topic,
    required User? currentUser,
    required void Function(void Function()) setMenuState,
  }) {
    if (currentUser == null ||
        (topic.userTopicOwner != true &&
            topic.createdByUserId != currentUser.id)) {
      return null;
    }
    final iconColor = Theme.of(context).colorScheme.onSurface.withValues(
          alpha: Theme.of(context).brightness == Brightness.light ? 0.58 : 0.75,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (topic.visibility == 'private' &&
            topic.userShared == true &&
            topic.userTopicOwner == true) ...[
          _FilterLeaveSharedButton(
            topic: topic,
            onUpdated: (updated) {
              _onTopicUpdatedFromAction(updated);
              setMenuState(() {});
            },
          ),
          const SizedBox(width: 5),
        ],
        if (topic.visibility == 'private' &&
            currentUser.isAdmin &&
            topic.createdByUserId == currentUser.id)
          _buildCompactActionIcon(
            icon: Icons.share,
            color: iconColor,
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
        const SizedBox(width: 5),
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
    final titleController = TextEditingController(text: topic.name);
    final descriptionController =
        TextEditingController(text: topic.description ?? '');
    final iconController = TextEditingController(text: topic.icon ?? '');
    final visibilityNotifier = ValueNotifier<String?>(topic.visibility);
    bool isUpdating = false;
    bool isDeleting = false;

    Future<void> handleSave(
      BuildContext sheetContext,
      String? newVisibility,
      void Function(void Function()) setSheetState,
    ) async {
      final title = titleController.text.trim();
      if (title.isEmpty) {
        AppSnackbar.showError(
            context, AppLocalizations.of(context)!.commonPleaseEnterTitle);
        return;
      }

      final normalizedVisibility = newVisibility ?? topic.visibility;
      final subscribedCount = topic.subscribedCount;
      bool proceed = true;
      if (normalizedVisibility == 'public' && topic.visibility == 'private') {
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
          topic.visibility == 'public' &&
          subscribedCount > 0) {
        proceed = await showDialog<bool>(
              context: sheetContext,
              builder: (ctx) {
                final l10n = AppLocalizations.of(ctx)!;
                return AlertDialog(
                  title: Text(l10n.topicsMakeTopicPrivateTitle),
                  content: Text(l10n.topicsMakeTopicPrivateMessage(
                      subscribedCount.toString())),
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
      if (!proceed || !mounted) return;

      final iconTrimmed = iconController.text.trim();
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      final ownTopics = topicsProvider.topics
          .where((t) =>
              t.createdByUserId == currentUser.id || t.userTopicOwner == true)
          .toList();
      if (iconTrimmed.isNotEmpty &&
          topicIconAlreadyUsed(ownTopics, iconTrimmed,
              excludeTopicId: topic.id)) {
        AppSnackbar.showError(
            context, duplicateTopicIconErrorMessage(iconTrimmed));
        return;
      }

      setSheetState(() => isUpdating = true);
      final result = await TopicService.updateTopic(
        topic.id,
        name: title,
        description: descriptionController.text.trim().isNotEmpty
            ? descriptionController.text.trim()
            : null,
        icon: iconTrimmed.isNotEmpty ? iconTrimmed : null,
        visibility: normalizedVisibility,
      );
      if (!mounted) return;
      setSheetState(() => isUpdating = false);

      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        await _refreshTopicsFromProvider();
        _onTopicUpdatedFromAction(updatedTopic);
        if (mounted) Navigator.of(sheetContext).pop();
        if (mounted) {
          AppSnackbar.showSuccess(
              context, AppLocalizations.of(context)!.topicsTopicUpdatedSuccess);
        }
      } else {
        final errorMessage = result['error'] as String? ??
            AppLocalizations.of(context)!.topicsTopicUpdateFailed;
        AppSnackbar.showError(context, errorMessage);
      }
    }

    Future<void> handleDelete(
      BuildContext sheetContext,
      void Function(void Function()) setSheetState,
    ) async {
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
      if (confirmed != true || !mounted) return;

      setSheetState(() => isDeleting = true);
      final result = await TopicService.deleteTopic(topic.id);
      if (!mounted) return;
      setSheetState(() => isDeleting = false);

      if (result['success'] == true) {
        await _refreshTopicsFromProvider();
        _mutateFilterState(() {
          _pendingTopicIds?.remove(topic.id);
        });
        if (mounted) Navigator.of(sheetContext).pop();
        if (mounted) {
          AppSnackbar.showSuccess(
              context, AppLocalizations.of(context)!.topicsTopicDeletedSuccess);
        }
      } else {
        final errorMessage = result['error'] as String? ??
            AppLocalizations.of(context)!.topicsTopicDeleteFailed;
        AppSnackbar.showError(context, errorMessage);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => TopicEditSheet(
          titleController: titleController,
          descriptionController: descriptionController,
          iconController: iconController,
          initialVisibility: topic.visibility,
          visibilityNotifier: visibilityNotifier,
          isUpdating: isUpdating,
          isDeleting: isDeleting,
          onSave: (ctx, newVisibility) =>
              handleSave(ctx, newVisibility, setSheetState),
          onDelete: (ctx) => handleDelete(ctx, setSheetState),
          onClose: () => Navigator.of(sheetContext).pop(),
          canSetPublic: currentUser.isAdmin,
        ),
      ),
    );

    titleController.dispose();
    descriptionController.dispose();
    iconController.dispose();
    visibilityNotifier.dispose();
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
    unawaited(_refreshTopicsFromProvider().then((_) {
      if (!mounted) return;
      _schedulePreview();
    }));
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
