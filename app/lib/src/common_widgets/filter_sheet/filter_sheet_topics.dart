part of 'filter_sheet.dart';

extension _FilterSheetStateTopics on _FilterSheetState {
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

  void _applyTopicActionUpdate(FilterSheetTopicActionUpdate update) {
    _mutateFilterState(() {
      if (update.topics != null) {
        _topicsOverride = List<Topic>.from(update.topics!);
      }
      if (update.selectedTopicIds != null) {
        _pendingTopicIds = Set<int>.from(update.selectedTopicIds!);
      }
      if (update.showLemmasWithoutTopic != null) {
        _pendingShowLemmasWithoutTopic = update.showLemmasWithoutTopic;
      }
    });
    if (update.schedulePreview) {
      _afterPendingChanged();
    }
  }

  /// Display order for non-public topics: shared private, then other private.
  static int _topicIslandDisplayGroup(Topic t) {
    if (t.sharedWithUsersCount > 0) return 0;
    return 1;
  }

  static bool _isPublicTopic(Topic t) => t.visibility == 'public';

  static int _publicTopicWordTypeSortGroup(Topic t) {
    final wordType = t.wordType.isNotEmpty
        ? t.wordType
        : (t.name.startsWith('Oxford') ? 'words' : 'sentences');
    return wordType == 'words' ? 1 : 0;
  }

  /// Display card count in a topic row for all topic types.
  int? _topicRowDisplayCount(Topic t) {
    if (widget.stabilizeTopicOrderUntilFreshCounts) return null;
    final topicCounts = widget.topicCounts;
    if (topicCounts == null) return null;
    final count = topicCounts[t.id];
    if (count == null || count <= 0) return null;
    return count;
  }

  void _sortTopicsIslandDisplayOrder(List<Topic> list) {
    list.sort((a, b) {
      final ga = _topicIslandDisplayGroup(a);
      final gb = _topicIslandDisplayGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  void _sortPublicTopicsByWordTypeThenName(List<Topic> list) {
    list.sort((a, b) {
      final ga = _publicTopicWordTypeSortGroup(a);
      final gb = _publicTopicWordTypeSortGroup(b);
      if (ga != gb) return ga.compareTo(gb);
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
    final userNonPublicTopics =
        userTopics.where((t) => !_isPublicTopic(t)).toList();
    _sortTopicsIslandDisplayOrder(userNonPublicTopics);
    final borrowedTopics = topics.where((topic) {
      if (widget.userId == null) return false;
      if (topic.userTopicOwner == true) return false;
      return topic.createdByUserId != widget.userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    final borrowedNonPublicTopics =
        borrowedTopics.where((t) => !_isPublicTopic(t)).toList();
    _sortTopicsIslandDisplayOrder(borrowedNonPublicTopics);
    final publicTopics = [
      ...userTopics.where(_isPublicTopic),
      ...borrowedTopics.where(_isPublicTopic),
    ];
    _sortPublicTopicsByWordTypeThenName(publicTopics);
    final allTopicIds = topics.map((t) => t.id).toSet();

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
    final topicActionsDelegate = widget.topicActionsDelegate;

    void selectOnlyTopic(int topicId) {
      _mutateFilterState(() {
        _pendingTopicIds = {topicId};
        _pendingShowLemmasWithoutTopic = false;
      });
      _afterPendingChanged();
    }

    void selectOnlyNoTopic() {
      _mutateFilterState(() {
        _pendingTopicIds = {};
        _pendingShowLemmasWithoutTopic = true;
      });
      _afterPendingChanged();
    }

    Widget buildTopicRow(Topic topic, {required bool borrowed}) {
      final isSelected = currentTopicIds.contains(topic.id);
      return _buildTopicFilterRow(
        key: ValueKey(
          borrowed ? 'borrowed_topic_${topic.id}' : 'topic_${topic.id}',
        ),
        icon: topic.icon ?? '📚',
        title: topic.name,
        count: _topicRowDisplayCount(topic),
        description: topic.description,
        isSelected: isSelected,
        trailingActions: _buildTopicActionTrailing(
          topic: topic,
          currentUser: currentUser,
          currentTopicIds: currentTopicIds,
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
    }

    final ownTopicIds = userTopics.map((t) => t.id).toSet();

    final topicRows = <Widget>[
      if (hasNoTopicChip)
        _buildTopicFilterRow(
          key: const ValueKey('filter_no_topic'),
          icon: '∅',
          title: AppLocalizations.of(context)!.filterNoTopicChip,
          description: AppLocalizations.of(context)!.filterNoTopicDescription,
          count: widget.countWithoutTopic,
          isSelected: noTopicOn,
          trailingActions: _buildNoTopicActionTrailing(
            currentUser: currentUser,
          ),
          onTap: () {
            _mutateFilterState(() {
              final current = _pendingShowLemmasWithoutTopic ??
                  widget.filterState.showLemmasWithoutTopic;
              _pendingShowLemmasWithoutTopic = !current;
            });
            _afterPendingChanged();
          },
          onLongPress: selectOnlyNoTopic,
        ),
      ...userNonPublicTopics.map((t) => buildTopicRow(t, borrowed: false)),
      ...borrowedNonPublicTopics.map((t) => buildTopicRow(t, borrowed: true)),
      ...publicTopics.map(
        (t) => buildTopicRow(t, borrowed: !ownTopicIds.contains(t.id)),
      ),
      _buildCreateTopicRow(
        onTap: () async {
          if (topicActionsDelegate == null) return;
          await topicActionsDelegate.onCreateTopic(
            context: context,
            currentUser: currentUser,
            topics: _effectiveTopics,
            selectedTopicIds: Set<int>.from(currentTopicIds),
            applyUpdate: _applyTopicActionUpdate,
          );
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
  Widget? _buildNoTopicActionTrailing({
    required User? currentUser,
  }) {
    if (widget.onOpenCardsWithoutTopic == null || currentUser == null) {
      return null;
    }
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
    );
    return _buildCompactActionIcon(
      icon: Icons.arrow_forward_ios,
      color: iconColor,
      tooltip: AppLocalizations.of(context)!.topicsTopicSettingsTooltip,
      onTap: () => widget.onOpenCardsWithoutTopic!(
        context,
        _pendingFilterSnapshot(),
      ),
    );
  }

  Widget? _buildTopicActionTrailing({
    required Topic topic,
    required User? currentUser,
    required Set<int> currentTopicIds,
  }) {
    final topicActionsDelegate = widget.topicActionsDelegate;
    if (topicActionsDelegate == null ||
        !topicActionsDelegate.canHandleTopicAction(
          topic: topic,
          currentUser: currentUser,
        )) {
      return null;
    }
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
    );
    return _buildCompactActionIcon(
      icon: Icons.arrow_forward_ios,
      color: iconColor,
      tooltip: AppLocalizations.of(context)!.topicsTopicSettingsTooltip,
      onTap: () async {
        await topicActionsDelegate.onTopicAction(
          context: context,
          topic: topic,
          currentUser: currentUser,
          topics: _effectiveTopics,
          selectedTopicIds: Set<int>.from(currentTopicIds),
          applyUpdate: _applyTopicActionUpdate,
        );
      },
    );
  }
}

