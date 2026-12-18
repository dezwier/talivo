import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/common_widgets/dismiss_modal_overlays.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_pack_levels.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';

part 'filter_sheet_search.dart';
part 'filter_sheet_learning.dart';
part 'filter_sheet_topics.dart';

/// Opens a drawer listing cards that have no topic island assigned.
typedef OnOpenCardsWithoutTopicDrawer = void Function(
  BuildContext context,
  PendingFilterSnapshot pending,
);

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

  /// Unfiltered catalog size (same number as the My cards card). Pending chips
  /// must not change this; only [appliedCountFiltered] / preview filtered may.
  final int? appliedCountTotal;

  /// Debounced preview of the filtered count for pending chips. The `total`
  /// in the result is only used when [appliedCountTotal] is still null.
  final Future<FilterSheetCount?> Function(PendingFilterSnapshot pending)?
      fetchCountPreview;

  /// When true with [fetchCountPreview], header counts stay hidden until the first preview completes
  /// (avoids flashing stale or misleading applied numbers while the preview request runs).
  final bool hideHeaderCountsUntilFirstPreview;

  /// When true, topic rows sort by name within group instead of by count until fresh counts load.
  final bool stabilizeTopicOrderUntilFreshCounts;

  /// [FilterSheetAnchor.bottom]: rounded top, drag handle above content (modal from bottom).
  /// [FilterSheetAnchor.top]: rounded bottom, safe area + handle at bottom edge (modal from top).
  final FilterSheetAnchor sheetAnchor;
  final FilterSheetTopicActionsDelegate? topicActionsDelegate;

  /// When set, the no-topic row shows a chevron that opens the cards drawer.
  final OnOpenCardsWithoutTopicDrawer? onOpenCardsWithoutTopic;

  /// When true, omit the topics section (Cards hub uses deck boxes instead).
  final bool hideTopicsSection;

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
    this.topicActionsDelegate,
    this.onOpenCardsWithoutTopic,
    this.hideTopicsSection = false,
  });

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  // Pending filter changes - only applied when drawer is closed
  Set<int>? _pendingTopicIds;
  bool? _pendingShowLemmasWithoutTopic;
  Set<String>? _pendingLearningStatus;
  Set<String>? _pendingCardKinds;
  Set<String>? _pendingWordTypes;
  List<Topic>? _topicsOverride;
  // Vocab levels (A1, B2, ...) whose packs are shown one by one.
  final Set<String> _expandedPackLevels = {};

  TextEditingController? _searchController;

  Timer? _previewDebounceTimer;
  static const Duration _previewDebounceMs = Duration(milliseconds: 300);
  int _previewRequestId = 0;
  int? _previewFiltered;
  int? _previewTotal;
  int? _previewScriptCards;
  int _previewScripts = 1;
  bool _headerPreviewSettled = false;

  /// True while the topic-island edit modal is open (nested over this sheet).
  /// Prevents [_runPreview] from calling [setState] while that route is active,
  /// which can trigger "wrong build scope" / framework assertions.
  final bool _topicIslandEditRouteOpen = false;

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

  PendingFilterSnapshot _pendingFilterSnapshot() {
    return PendingFilterSnapshot(
      topicIds: Set<int>.from(
          _pendingTopicIds ?? widget.filterState.selectedTopicIds),
      showLemmasWithoutTopic: _pendingShowLemmasWithoutTopic ??
          widget.filterState.showLemmasWithoutTopic,
      learningStatus: Set<String>.from(
          _pendingLearningStatus ?? widget.filterState.selectedLearningStatus),
      cardKinds: Set<String>.from(
          _pendingCardKinds ?? widget.filterState.selectedCardKinds),
      wordTypes: Set<String>.from(
          _pendingWordTypes ?? widget.filterState.selectedWordTypes),
    );
  }

  Future<void> _runPreview() async {
    if (!mounted) return;
    if (widget.fetchCountPreview == null) return;
    if (_topicIslandEditRouteOpen) return;
    final pending = _pendingFilterSnapshot();
    final req = ++_previewRequestId;

    FilterSheetCount? pair;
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
        _previewScriptCards = pair.scriptCards;
        _previewScripts = pair.scripts;
      } else {
        _previewFiltered = null;
        _previewTotal = null;
        _previewScriptCards = null;
        _previewScripts = 1;
      }
    });
  }

  void _initializePendingState() {
    // Initialize pending state from current filter (preserve user's choice, including "no topics")
    final currentSelected = Set<int>.from(widget.filterState.selectedTopicIds);

    _pendingTopicIds = currentSelected;

    _pendingShowLemmasWithoutTopic = widget.filterState.showLemmasWithoutTopic;

    // Initialize learning status - default to all if empty
    if (widget.filterState.selectedLearningStatus.isEmpty) {
      _pendingLearningStatus = Set.of(kAllLearningStatuses);
    } else {
      _pendingLearningStatus =
          Set<String>.from(widget.filterState.selectedLearningStatus);
    }

    if (widget.filterState.selectedCardKinds.isEmpty) {
      _pendingCardKinds = Set.of(kAllCardKinds);
    } else {
      _pendingCardKinds =
          Set<String>.from(widget.filterState.selectedCardKinds);
    }

    // No word-type (POS) filter in the sheet: applying it always takes every word type.
    _pendingWordTypes = Set.of(kAllConceptWordTypes);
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
        final currentSelected = Set<int>.from(
            _pendingTopicIds ?? oldWidget.filterState.selectedTopicIds);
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
      cardKinds: _pendingCardKinds ?? widget.filterState.selectedCardKinds,
      wordTypes: _pendingWordTypes ?? widget.filterState.selectedWordTypes,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          if (consumeSuppressModalDismissSideEffects()) return;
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
          final displayTotal = widget.appliedCountTotal ?? _previewTotal;
          final hasCounts = displayFiltered != null && displayTotal != null;
          final showCount = hasCounts &&
              (widget.fetchCountPreview == null ||
                  !widget.hideHeaderCountsUntilFirstPreview ||
                  _headerPreviewSettled);
          final mq = MediaQuery.of(context);
          final isTop = widget.sheetAnchor == FilterSheetAnchor.top;
          final titleRow = Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 5.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  AppLocalizations.of(context)!.filterCardFiltersTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                // The count takes all the room up to the close button, so the
                // button stays at the edge when the count appears.
                Expanded(
                  child: showCount
                      ? Padding(
                          padding: const EdgeInsets.only(left: 10, right: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FilterSheetHeaderCount(
                              filtered: displayFiltered,
                              total: displayTotal,
                              scriptCards: _previewFiltered == null
                                  ? null
                                  : _previewScriptCards,
                              scripts: _previewScripts,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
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
          final scrollBottomPad = isTop ? 16.0 : (mq.padding.bottom + 16);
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
                  _buildCardKindFilter(),
                  if (!widget.hideTopicsSection) ...[
                    const Divider(height: 1),
                    _buildTopicsFilter(),
                  ],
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
  Future<FilterSheetCount?> Function(PendingFilterSnapshot pending)?
      fetchCountPreview,
  bool hideHeaderCountsUntilFirstPreview = false,
  bool stabilizeTopicOrderUntilFreshCounts = false,
  FilterSheetTopicActionsDelegate? topicActionsDelegate,
  OnOpenCardsWithoutTopicDrawer? onOpenCardsWithoutTopic,
  bool hideTopicsSection = false,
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
        stabilizeTopicOrderUntilFreshCounts:
            stabilizeTopicOrderUntilFreshCounts,
        sheetAnchor: FilterSheetAnchor.bottom,
        topicActionsDelegate: topicActionsDelegate,
        onOpenCardsWithoutTopic: onOpenCardsWithoutTopic,
        hideTopicsSection: hideTopicsSection,
      ),
    ),
  );
}
