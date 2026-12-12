part of 'filter_sheet.dart';

extension _FilterSheetStateTopics on _FilterSheetState {
  List<Topic> get _effectiveTopics => _topicsOverride ?? widget.topics;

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

  /// Display card count in a topic row for all topic types.
  int? _topicRowDisplayCount(Topic t) {
    if (widget.stabilizeTopicOrderUntilFreshCounts) return null;
    final topicCounts = widget.topicCounts;
    if (topicCounts == null) return null;
    final count = topicCounts[t.id];
    if (count == null || count <= 0) return null;
    return count;
  }

  Widget _buildTopicsFilter() {
    final groups = FilterSheetTopicOrder.grouped(
      _effectiveTopics,
      userId: widget.userId,
    );
    final userNonPublicTopics = groups.userNonPublic;
    final borrowedNonPublicTopics = groups.borrowedNonPublic;
    final publicTopics = groups.publicTopics;
    final allTopicIds = {
      ...userNonPublicTopics.map((t) => t.id),
      ...borrowedNonPublicTopics.map((t) => t.id),
      ...publicTopics.map((t) => t.id),
    };

    if (allTopicIds.isEmpty &&
        (widget.countWithoutTopic == null || widget.countWithoutTopic! == 0)) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilterSheetSectionTitle(AppLocalizations.of(context)!.navTopicIslands),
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
      return FilterSheetTopicRow(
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

    // Packs of one level (A1.1 Vocab ... A1.5 Vocab) share a row that turns them all on or
    // off and opens to the single packs.
    Widget buildPackLevelRow(String level, List<Topic> packs) {
      final l10n = AppLocalizations.of(context)!;
      final ids = {for (final t in packs) t.id};
      final selected = ids.where(currentTopicIds.contains).length;
      final expanded = _expandedPackLevels.contains(level);
      final counts = packs.map(_topicRowDisplayCount).whereType<int>();
      final theme = Theme.of(context);
      return FilterSheetTopicRow(
        key: ValueKey('pack_level_$level'),
        icon: '📚',
        title: level,
        count: counts.isEmpty ? null : counts.reduce((a, b) => a + b),
        description: l10n.filterPackLevelPacksOn(selected, packs.length),
        isSelected: selected == ids.length,
        trailingActions: FilterSheetCompactActionIcon(
          icon: expanded ? Icons.expand_less : Icons.expand_more,
          color: theme.colorScheme.onSurface.withValues(
            alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
          ),
          tooltip: l10n.filterPackLevelShowPacks,
          onTap: () => _mutateFilterState(() {
            if (!_expandedPackLevels.remove(level)) _expandedPackLevels.add(level);
          }),
        ),
        onTap: () {
          _mutateFilterState(() {
            final newSet = Set<int>.from(currentTopicIds);
            if (selected == ids.length) {
              newSet.removeAll(ids);
            } else {
              newSet.addAll(ids);
            }
            _pendingTopicIds = newSet;
          });
          _afterPendingChanged();
        },
        onLongPress: () {
          _mutateFilterState(() {
            _pendingTopicIds = Set<int>.from(ids);
            _pendingShowLemmasWithoutTopic = false;
          });
          _afterPendingChanged();
        },
      );
    }

    final ownTopicIds = {
      for (final t in _effectiveTopics)
        if (widget.userId != null &&
            (t.createdByUserId == widget.userId || t.userTopicOwner == true))
          t.id,
    };

    List<Widget> buildPublicRows() {
      final rows = <Widget>[];
      final packsByLevel = <String, List<Topic>>{};
      for (final t in publicTopics) {
        final level = FilterSheetTopicOrder.packLevel(t);
        if (level != null) packsByLevel.putIfAbsent(level, () => []).add(t);
      }
      final shownLevels = <String>{};
      for (final t in publicTopics) {
        final level = FilterSheetTopicOrder.packLevel(t);
        final packs = level == null ? null : packsByLevel[level]!;
        if (packs == null || packs.length < 2) {
          rows.add(buildTopicRow(t, borrowed: !ownTopicIds.contains(t.id)));
          continue;
        }
        if (!shownLevels.add(level!)) continue;
        rows.add(buildPackLevelRow(level, packs));
        if (_expandedPackLevels.contains(level)) {
          rows.addAll(packs.map(
            (p) => Padding(
              key: ValueKey('pack_${p.id}'),
              padding: const EdgeInsets.only(left: 24),
              child: buildTopicRow(p, borrowed: !ownTopicIds.contains(p.id)),
            ),
          ));
        }
      }
      return rows;
    }

    final topicRows = <Widget>[
      if (hasNoTopicChip)
        FilterSheetTopicRow(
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
      ...buildPublicRows(),
      FilterSheetCreateTopicRow(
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
              FilterSheetSectionTitle(AppLocalizations.of(context)!.navTopicIslands),
              const Spacer(),
              FilterSheetAllOnButton(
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
    return FilterSheetCompactActionIcon(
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
    return FilterSheetCompactActionIcon(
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

