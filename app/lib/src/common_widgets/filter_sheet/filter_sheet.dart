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
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart'
    show showUserProfileDrawer;
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_island_remove_confirm_dialog.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/constants/app_typography.dart';

part 'filter_sheet_widgets.dart';
part 'filter_sheet_search.dart';
part 'filter_sheet_learning.dart';
part 'filter_sheet_topics.dart';

/// Where the filter surface is anchored in the window.
enum FilterSheetAnchor {
  bottom,
  top,
}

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

  /// Optional content shown below the filter sections (e.g. dictionary sort and language visibility).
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

  /// When true with [fetchCountPreview], header counts stay hidden until the first preview completes
  /// (avoids flashing stale or misleading applied numbers while the preview request runs).
  final bool hideHeaderCountsUntilFirstPreview;

  /// When true, topic rows sort by name within group instead of by count until fresh counts load.
  final bool stabilizeTopicOrderUntilFreshCounts;

  /// [FilterSheetAnchor.bottom]: rounded top, drag handle above content (modal from bottom).
  /// [FilterSheetAnchor.top]: rounded bottom, safe area + handle at bottom edge (modal from top).
  final FilterSheetAnchor sheetAnchor;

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
    this.hideHeaderCountsUntilFirstPreview = false,
    this.stabilizeTopicOrderUntilFreshCounts = false,
    this.sheetAnchor = FilterSheetAnchor.bottom,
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
  bool _headerPreviewSettled = false;

  /// True while the topic-island edit modal is open (nested over this sheet).
  /// Prevents [_runPreview] from calling [setState] while that route is active,
  /// which can trigger "wrong build scope" / framework assertions.
  bool _topicIslandEditRouteOpen = false;

  bool get _showSearchSection {
    return widget.searchQuery != null && widget.onSearchQueryChanged != null;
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
    if (_topicIslandEditRouteOpen) return;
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

    if (!mounted || req != _previewRequestId || _topicIslandEditRouteOpen) {
      return;
    }
    setState(() {
      if (widget.hideHeaderCountsUntilFirstPreview) {
        _headerPreviewSettled = true;
      }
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

  @override
  void didUpdateWidget(FilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If topics changed (e.g., after login), re-initialize pending state
    if (oldWidget.topics != widget.topics ||
        oldWidget.userId != widget.userId) {
      _topicsOverride = null;
      final userChanged = oldWidget.userId != widget.userId;
      if (userChanged) {
        _initializePendingState();
      } else {
        final oldTopicIds = oldWidget.topics.map((t) => t.id).toSet();
        final newTopicIds = widget.topics.map((t) => t.id).toSet();
        final currentSelected =
            Set<int>.from(_pendingTopicIds ?? oldWidget.filterState.selectedTopicIds);
        final hadAllOldSelected = oldTopicIds.isNotEmpty &&
            oldTopicIds.every((id) => currentSelected.contains(id));

        final nextSelected = currentSelected.intersection(newTopicIds);
        if (hadAllOldSelected) {
          nextSelected.addAll(newTopicIds);
        }
        _pendingTopicIds = nextSelected;
      }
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

  /// Used by [filter_sheet] extensions (extensions cannot call [setState]).
  void _mutateFilterState(VoidCallback fn) => setState(fn);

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
          final baseShowCount = widget.appliedCountFiltered != null &&
              widget.appliedCountTotal != null;
          final showCount = baseShowCount &&
              (widget.fetchCountPreview == null ||
                  !widget.hideHeaderCountsUntilFirstPreview ||
                  _headerPreviewSettled);
          final mq = MediaQuery.of(context);
          final isTop = widget.sheetAnchor == FilterSheetAnchor.top;
          final titleRow = Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 10.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.filterCardFiltersTitle,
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
                const SizedBox(height: 0),
                Text(
                  AppLocalizations.of(context)!.filterCardFiltersSubtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
          final handle = Container(
            margin: EdgeInsets.only(
              top: isTop ? 0 : 12,
              bottom: isTop ? 12 : 0,
            ),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          );
          final scrollBottomPad =
              isTop ? 16.0 : (mq.padding.bottom + 16);
          final flexible = Flexible(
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
                  _buildAdvancedSection(),
                  SizedBox(height: scrollBottomPad),
                ],
              ),
            ),
          );
          return Container(
            height: height,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: isTop
                  ? const BorderRadius.vertical(bottom: Radius.circular(20))
                  : const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: isTop
                  ? [
                      SizedBox(height: mq.padding.top + 4),
                      titleRow,
                      flexible,
                      Center(child: handle),
                      SizedBox(height: mq.padding.bottom > 0 ? 4 : 0),
                    ]
                  : [
                      Center(child: handle),
                      titleRow,
                      flexible,
                    ],
            ),
          );
        },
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
  bool hideHeaderCountsUntilFirstPreview = false,
  bool stabilizeTopicOrderUntilFreshCounts = false,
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
        hideHeaderCountsUntilFirstPreview: hideHeaderCountsUntilFirstPreview,
        stabilizeTopicOrderUntilFreshCounts: stabilizeTopicOrderUntilFreshCounts,
        sheetAnchor: FilterSheetAnchor.bottom,
      ),
    ),
  );
}
