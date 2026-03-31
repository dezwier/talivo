import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_share_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_edit_sheet.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'filter_interface.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Generic bottom sheet widget for filtering concepts
class FilterSheet extends StatefulWidget {
  final FilterState filterState;
  final FilterUpdateCallback onApplyFilters;
  final List<Topic> topics;
  final bool isLoadingTopics;
  final int? userId; // User ID for determining my vs borrowed topics
  /// When set, shows a "Search" section at the top with a text field.
  final String? searchQuery;
  final ValueChanged<String>? onSearchQueryChanged;

  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  /// Optional content shown below the filter sections (e.g. visibility options for dictionary).
  final Widget? trailingContent;

  /// Called when the sheet is dismissed, after applying filter changes. Use to apply pending state from [trailingContent].
  final VoidCallback? onTrailingApplyPending;

  /// When non-null and > 0, shows a "No topic" chip in the topics section to toggle including topic-less cards.
  final int? countWithoutTopic;

  /// Optional per-topic card counts shown in topic rows.
  final Map<int, int>? topicCounts;

  /// Currently applied match count (e.g. cards matching filters).
  final int? appliedCountFiltered;

  /// Total pool size (e.g. all user concepts).
  final int? appliedCountTotal;

  /// Debounced preview of [appliedCountFiltered] / [appliedCountTotal] for pending chips (dictionary + learn).
  final Future<({int filtered, int total})?> Function(
      PendingFilterSnapshot pending)? fetchCountPreview;

  const FilterSheet({
    super.key,
    required this.filterState,
    required this.onApplyFilters,
    required this.topics,
    this.isLoadingTopics = false,
    this.userId,
    this.searchQuery,
    this.onSearchQueryChanged,
    this.scrollController,
    this.trailingContent,
    this.onTrailingApplyPending,
    this.countWithoutTopic,
    this.topicCounts,
    this.appliedCountFiltered,
    this.appliedCountTotal,
    this.fetchCountPreview,
  });

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  // Pending filter changes - only applied when drawer is closed
  Set<int>? _pendingTopicIds;
  bool? _pendingShowLemmasWithoutTopic;
  Set<String>? _pendingLearningStatus;
  List<Topic>? _topicsOverride;

  TextEditingController? _searchController;

  Timer? _previewDebounceTimer;
  static const Duration _previewDebounceMs = Duration(milliseconds: 300);
  int _previewRequestId = 0;
  int? _previewFiltered;
  int? _previewTotal;
  bool _isAdvancedExpanded = false;

  bool get _showSearchSection {
    return widget.searchQuery != null && widget.onSearchQueryChanged != null;
  }

  // Helper method to capitalize words in a string
  String _capitalizeWords(String text) {
    if (text.isEmpty) return text;
    return text.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }

  @override
  void initState() {
    super.initState();
    _initializePendingState();
    if (widget.searchQuery != null && widget.onSearchQueryChanged != null) {
      _searchController = TextEditingController(text: widget.searchQuery);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedulePreview());
  }

  @override
  void dispose() {
    _previewDebounceTimer?.cancel();
    _searchController?.dispose();
    super.dispose();
  }

  void _schedulePreview() {
    if (widget.fetchCountPreview == null) return;
    _previewDebounceTimer?.cancel();
    _previewDebounceTimer = Timer(_previewDebounceMs, _runPreview);
  }

  void _afterPendingChanged() {
    _schedulePreview();
  }

  Future<void> _runPreview() async {
    if (!mounted) return;
    if (widget.fetchCountPreview == null) return;
    final pending = PendingFilterSnapshot(
      topicIds: Set<int>.from(
          _pendingTopicIds ?? widget.filterState.selectedTopicIds),
      showLemmasWithoutTopic: _pendingShowLemmasWithoutTopic ??
          widget.filterState.showLemmasWithoutTopic,
      learningStatus: Set<String>.from(
          _pendingLearningStatus ?? widget.filterState.selectedLearningStatus),
    );
    final req = ++_previewRequestId;

    ({int filtered, int total})? pair;
    try {
      pair = await widget.fetchCountPreview!(pending);
    } catch (_) {
      pair = null;
    }

    if (!mounted || req != _previewRequestId) return;
    setState(() {
      if (pair != null) {
        _previewFiltered = pair.filtered;
        _previewTotal = pair.total;
      } else {
        _previewFiltered = null;
        _previewTotal = null;
      }
    });
  }

  void _initializePendingState() {
    // Initialize pending state from current filter (preserve user's choice, including "no topics")
    final allTopicIds = widget.topics.map((t) => t.id).toSet();
    final currentSelected = Set<int>.from(widget.filterState.selectedTopicIds);

    // Only add new topics if user had all available topics selected (e.g. new topics after login)
    final allCurrentlySelected = allTopicIds.isNotEmpty &&
        currentSelected.length >= allTopicIds.length &&
        allTopicIds.every((id) => currentSelected.contains(id));
    if (allCurrentlySelected) {
      final newTopics = allTopicIds.difference(currentSelected);
      _pendingTopicIds = newTopics.isNotEmpty
          ? currentSelected.union(newTopics)
          : currentSelected;
    } else {
      _pendingTopicIds = currentSelected;
    }

    _pendingShowLemmasWithoutTopic = widget.filterState.showLemmasWithoutTopic;

    // Initialize learning status - default to all if empty
    if (widget.filterState.selectedLearningStatus.isEmpty) {
      _pendingLearningStatus = {'new', 'due', 'practiced', 'graduated'};
    } else {
      _pendingLearningStatus =
          Set<String>.from(widget.filterState.selectedLearningStatus);
    }
  }

  List<Topic> get _effectiveTopics => _topicsOverride ?? widget.topics;

  @override
  void didUpdateWidget(FilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If topics changed (e.g., after login), re-initialize pending state
    if (oldWidget.topics != widget.topics ||
        oldWidget.userId != widget.userId) {
      _topicsOverride = null;
      _initializePendingState();
      // Trigger rebuild to show updated state
      if (mounted) {
        setState(() {});
      }
    }
    // Keep search field in sync if parent searchQuery changed from outside
    final searchSectionVisible = _showSearchSection;
    final queryChanged = oldWidget.searchQuery != widget.searchQuery;
    final controllerExists = _searchController != null;
    final textOutOfSync =
        controllerExists && _searchController!.text != widget.searchQuery;
    if (searchSectionVisible && queryChanged && textOutOfSync) {
      _searchController!.text = widget.searchQuery ?? '';
    }
  }

  void _applyPendingChanges() {
    // Apply all pending filter changes via callback
    widget.onApplyFilters(
      topicIds: _pendingTopicIds ?? widget.filterState.selectedTopicIds,
      showLemmasWithoutTopic: _pendingShowLemmasWithoutTopic ??
          widget.filterState.showLemmasWithoutTopic,
      learningStatus:
          _pendingLearningStatus ?? widget.filterState.selectedLearningStatus,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) {
        if (didPop) {
          // Apply pending changes when the sheet is dismissed
          _applyPendingChanges();
          widget.onTrailingApplyPending?.call();
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = widget.scrollController != null
              ? constraints.maxHeight
              : MediaQuery.of(context).size.height * 0.9;
          final displayFiltered =
              _previewFiltered ?? widget.appliedCountFiltered;
          final displayTotal = _previewTotal ?? widget.appliedCountTotal;
          final showCount = widget.appliedCountFiltered != null &&
              widget.appliedCountTotal != null;
          return Container(
            height: height,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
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
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.filterFiltersTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      if (showCount) ...[
                        const SizedBox(width: 10),
                        FilterSheetHeaderCount(
                          filtered: displayFiltered,
                          total: displayTotal,
                        ),
                      ],
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () {
                          _applyPendingChanges();
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
                // Content
                Flexible(
                  child: SingleChildScrollView(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_showSearchSection) ...[
                          _buildSearchSection(),
                          const Divider(height: 1),
                        ],
                        _buildTopicsFilter(),
                        if (widget.trailingContent != null) ...[
                          _buildAdvancedSection(),
                        ],
                        // Bottom padding
                        SizedBox(
                            height: MediaQuery.of(context).padding.bottom + 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchSection() {
    final controller = _searchController!;
    final onChanged = widget.onSearchQueryChanged!;
    return StatefulBuilder(
      builder: (context, setMenuState) {
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TextField(
                  controller: controller,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (value) {
                    onChanged(value);
                    setMenuState(() {});
                    _afterPendingChanged();
                  },
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.filterSearchHint,
                    prefixIcon: Icon(
                      Icons.search,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.clear,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                            onPressed: () {
                              controller.clear();
                              onChanged('');
                              setMenuState(() {});
                              _afterPendingChanged();
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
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

  Widget _buildTopicsFilter() {
    final topics = _effectiveTopics;
    final userTopics = topics
        .where((topic) =>
            widget.userId != null && topic.createdByUserId == widget.userId)
        .toList();
    final borrowedTopics = topics.where((topic) {
      if (widget.userId == null) return false;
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
            trailingActions:
                _buildTopicOwnerActions(topic: topic, currentUser: currentUser),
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
            trailingActions:
                _buildTopicOwnerActions(topic: topic, currentUser: currentUser),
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
                        if (hasNoTopicChip)
                          _pendingShowLemmasWithoutTopic = false;
                      } else {
                        currentSet.addAll(allTopicIds);
                        _pendingTopicIds = currentSet;
                        if (hasNoTopicChip)
                          _pendingShowLemmasWithoutTopic = true;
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

  Widget _buildLearningStatusFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentStatus =
            _pendingLearningStatus ?? widget.filterState.selectedLearningStatus;
        final allStatuses = {'new', 'due', 'practiced', 'graduated'};
        final allSelected = currentStatus.length == allStatuses.length &&
            currentStatus.containsAll(allStatuses);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(
                  AppLocalizations.of(context)!.filterStatusSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterChip(
                      key: const ValueKey('filter_status_new'),
                      label: AppLocalizations.of(context)!.filterStatusNew,
                      isSelected: currentStatus.contains('new'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('new')) {
                            newSet.remove('new');
                          } else {
                            newSet.add('new');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_practiced'),
                      label: AppLocalizations.of(context)!.filterStatusLearning,
                      isSelected: currentStatus.contains('practiced'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('practiced')) {
                            newSet.remove('practiced');
                          } else {
                            newSet.add('practiced');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_graduated'),
                      label:
                          AppLocalizations.of(context)!.filterStatusGraduated,
                      isSelected: currentStatus.contains('graduated'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('graduated')) {
                            newSet.remove('graduated');
                          } else {
                            newSet.add('graduated');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_due'),
                      label: AppLocalizations.of(context)!.filterStatusDue,
                      isSelected: currentStatus.contains('due'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('due')) {
                            newSet.remove('due');
                          } else {
                            newSet.add('due');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          if (allSelected) {
                            _pendingLearningStatus = <String>{};
                          } else {
                            _pendingLearningStatus =
                                Set<String>.from(allStatuses);
                          }
                        });
                        _afterPendingChanged();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68),
            fontWeight: FontWeight.w600,
          ),
    );
  }

  Widget _buildAdvancedSection() {
    final l10n = AppLocalizations.of(context)!;
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: EdgeInsets.zero,
        initiallyExpanded: _isAdvancedExpanded,
        trailing: const SizedBox.shrink(),
        onExpansionChanged: (expanded) {
          setState(() => _isAdvancedExpanded = expanded);
        },
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.createAdvancedLabel,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(width: 4),
            Icon(
              _isAdvancedExpanded
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_right_rounded,
              size: 18,
            ),
          ],
        ),
        children: [
          _buildLearningStatusFilter(),
          const Divider(height: 1),
          widget.trailingContent!,
        ],
      ),
    );
  }

  Widget _buildVerticalTitle(String title) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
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
        setState(() {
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
        setState(() {
          _topicsOverride = refreshedTopics;
          if (hadAllSelected) {
            _pendingTopicIds = currentTopicIds.union(refreshedIds);
          }
        });
        _afterPendingChanged();
      },
    );
  }

  Widget? _buildTopicOwnerActions({
    required Topic topic,
    required User? currentUser,
  }) {
    if (currentUser == null || topic.createdByUserId != currentUser.id) {
      return null;
    }
    final iconColor = Theme.of(context).colorScheme.onSurface.withValues(
          alpha: Theme.of(context).brightness == Brightness.light ? 0.58 : 0.75,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (topic.visibility == 'private' && currentUser.isAdmin)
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

  Widget _buildCompactActionIcon({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 14,
        containedInkWell: false,
        child: Padding(
          padding: const EdgeInsets.all(3.0),
          child: Icon(icon, size: 17, color: color),
        ),
      ),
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
          .where((t) => t.createdByUserId == currentUser.id)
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
        setState(() {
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
      setState(() {
        _topicsOverride = base;
      });
    }
    unawaited(_refreshTopicsFromProvider());
  }

  Future<void> _refreshTopicsFromProvider() async {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    await topicsProvider.refresh();
    if (!mounted) return;
    setState(() {
      _topicsOverride = List<Topic>.from(topicsProvider.topics);
    });
  }

  Widget _buildAllOnButton({
    required bool allSelected,
    required VoidCallback? onPressed,
    bool isEnabled = true,
  }) {
    final isDisabled = !isEnabled || onPressed == null;

    return GestureDetector(
      onTap: isDisabled ? null : onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0),
            width: 1,
            style: BorderStyle.solid,
          ),
        ),
        child: Text(
          allSelected
              ? AppLocalizations.of(context)!.filterAllOff
              : AppLocalizations.of(context)!.filterAllOn,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isDisabled
                    ? Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.3)
                    : Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.5),
                fontSize: AppTypography.scaleFontSize(12),
              ),
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    Key? key,
    required String label,
    required bool isSelected,
    required VoidCallback? onTap,
    bool isEnabled = true,
    String? icon,
    double? minWidth,
  }) {
    final isDisabled = !isEnabled || onTap == null;

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Container(
        key: key,
        constraints:
            minWidth != null ? BoxConstraints(minWidth: minWidth) : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isDisabled
              ? Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5)
              : isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDisabled
                ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.1)
                : isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: icon != null && icon.isNotEmpty
            ? Text(
                icon,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.2,
                  color: isDisabled
                      ? Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  color: isDisabled
                      ? Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                ),
              ),
      ),
    );
  }

  Widget _buildTopicFilterRow({
    Key? key,
    required String icon,
    required String title,
    String? description,
    int? count,
    required bool isSelected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    Widget? trailingActions,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                icon,
                style: const TextStyle(fontSize: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (count != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            count.toString(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (description != null && description.trim().isNotEmpty)
                      Text(
                        description.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailingActions != null) ...[
                const SizedBox(width: 3),
                trailingActions,
                const SizedBox(width: 6),
              ],
              Theme(
                data: Theme.of(context).copyWith(
                  checkboxTheme: Theme.of(context).checkboxTheme.copyWith(
                        visualDensity:
                            const VisualDensity(horizontal: -4, vertical: -4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                ),
                child: Checkbox(
                  value: isSelected,
                  onChanged: (_) => onTap(),
                  activeColor: theme.colorScheme.primary.withValues(
                    alpha: theme.brightness == Brightness.light ? 0.85 : 1,
                  ),
                  side: BorderSide(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: theme.brightness == Brightness.light ? 0.35 : 0.6,
                    ),
                    width: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCreateTopicRow({
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 14.0),
          child: Row(
            children: [
              Icon(
                Icons.add,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Add Topic Island',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Helper function to show the filter bottom sheet
void showFilterSheet({
  required BuildContext context,
  required FilterState filterState,
  required FilterUpdateCallback onApplyFilters,
  required List<Topic> topics,
  bool isLoadingTopics = false,
  int? userId,
  String? searchQuery,
  ValueChanged<String>? onSearchQueryChanged,
  Widget? trailingContent,
  VoidCallback? onTrailingApplyPending,
  int? countWithoutTopic,
  Map<int, int>? topicCounts,
  int? appliedCountFiltered,
  int? appliedCountTotal,
  Future<({int filtered, int total})?> Function(PendingFilterSnapshot pending)?
      fetchCountPreview,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => FilterSheet(
        filterState: filterState,
        onApplyFilters: onApplyFilters,
        topics: topics,
        isLoadingTopics: isLoadingTopics,
        userId: userId,
        searchQuery: searchQuery,
        onSearchQueryChanged: onSearchQueryChanged,
        scrollController: scrollController,
        trailingContent: trailingContent,
        onTrailingApplyPending: onTrailingApplyPending,
        countWithoutTopic: countWithoutTopic,
        topicCounts: topicCounts,
        appliedCountFiltered: appliedCountFiltered,
        appliedCountTotal: appliedCountTotal,
        fetchCountPreview: fetchCountPreview,
      ),
    ),
  );
}
