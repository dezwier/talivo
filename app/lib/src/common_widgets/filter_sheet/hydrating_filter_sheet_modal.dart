import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';

/// Opens the filter sheet immediately, then hydrates topic counts in the modal.
/// With [applyNeedsConnection] the filters are off while there is no connection.
/// When [listenToTopicsProvider] changes the sheet lists [currentTopics] (its decks of one kind).
void showHydratingFilterSheet({
  required BuildContext context,
  required FilterState filterState,
  required FilterUpdateCallback onApplyFilters,
  required List<Topic> topics,
  required int? userId,
  required List<String> topicCountsLanguageCodes,
  TopicsProvider? listenToTopicsProvider,
  List<Topic> Function()? currentTopics,
  String? searchQuery,
  ValueChanged<String>? onSearchQueryChanged,
  Widget? trailingContent,
  VoidCallback? onTrailingApplyPending,
  int? countWithoutTopic,
  int? appliedCountFiltered,
  int? appliedCountTotal,
  Future<FilterSheetCount?> Function(PendingFilterSnapshot pending)?
      fetchCountPreview,
  bool hideHeaderCountsUntilFirstPreview = false,
  FilterSheetTopicActionsDelegate? topicActionsDelegate,
  OnOpenCardsWithoutTopicDrawer? onOpenCardsWithoutTopic,
  Future<int?> Function()? onRefreshCountWithoutTopic,
  required Future<Map<int, int>?> Function(
    List<Topic> topics,
    List<String> languageCodes,
  ) loadTopicCounts,
  FilterSheetAnchor sheetAnchor = FilterSheetAnchor.bottom,
  bool hideTopicsSection = false,
  bool applyNeedsConnection = false,
}) {
  Widget buildHost() => _HydratingFilterSheetHost(
        filterState: filterState,
        onApplyFilters: onApplyFilters,
        initialTopics: topics,
        userId: userId,
        topicCountsLanguageCodes: topicCountsLanguageCodes,
        listenToTopicsProvider: listenToTopicsProvider,
        currentTopics: currentTopics,
        searchQuery: searchQuery,
        onSearchQueryChanged: onSearchQueryChanged,
        trailingContent: trailingContent,
        onTrailingApplyPending: onTrailingApplyPending,
        countWithoutTopic: countWithoutTopic,
        appliedCountFiltered: appliedCountFiltered,
        appliedCountTotal: appliedCountTotal,
        fetchCountPreview: fetchCountPreview,
        hideHeaderCountsUntilFirstPreview: hideHeaderCountsUntilFirstPreview,
        topicActionsDelegate: topicActionsDelegate,
        onOpenCardsWithoutTopic: onOpenCardsWithoutTopic,
        onRefreshCountWithoutTopic: onRefreshCountWithoutTopic,
        loadTopicCounts: loadTopicCounts,
        sheetAnchor: sheetAnchor,
        hideTopicsSection: hideTopicsSection,
        applyNeedsConnection: applyNeedsConnection,
      );

  if (sheetAnchor == FilterSheetAnchor.top) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.topCenter,
          child: FractionallySizedBox(
            heightFactor: 0.92,
            widthFactor: 1,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -1),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: buildHost(),
            ),
          ),
        );
      },
    );
    return;
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (modalContext) => buildHost(),
  );
}

class _HydratingFilterSheetHost extends StatefulWidget {
  const _HydratingFilterSheetHost({
    required this.filterState,
    required this.onApplyFilters,
    required this.initialTopics,
    required this.userId,
    required this.topicCountsLanguageCodes,
    this.listenToTopicsProvider,
    this.currentTopics,
    this.searchQuery,
    this.onSearchQueryChanged,
    this.trailingContent,
    this.onTrailingApplyPending,
    this.countWithoutTopic,
    this.appliedCountFiltered,
    this.appliedCountTotal,
    this.fetchCountPreview,
    this.hideHeaderCountsUntilFirstPreview = false,
    this.topicActionsDelegate,
    this.onOpenCardsWithoutTopic,
    this.onRefreshCountWithoutTopic,
    required this.loadTopicCounts,
    this.sheetAnchor = FilterSheetAnchor.bottom,
    this.hideTopicsSection = false,
    this.applyNeedsConnection = false,
  });

  final FilterState filterState;
  final FilterUpdateCallback onApplyFilters;
  final List<Topic> initialTopics;
  final int? userId;
  final List<String> topicCountsLanguageCodes;
  final TopicsProvider? listenToTopicsProvider;
  final List<Topic> Function()? currentTopics;
  final String? searchQuery;
  final ValueChanged<String>? onSearchQueryChanged;
  final Widget? trailingContent;
  final VoidCallback? onTrailingApplyPending;
  final int? countWithoutTopic;
  final int? appliedCountFiltered;
  final int? appliedCountTotal;
  final Future<FilterSheetCount?> Function(PendingFilterSnapshot pending)?
      fetchCountPreview;
  final bool hideHeaderCountsUntilFirstPreview;
  final FilterSheetTopicActionsDelegate? topicActionsDelegate;
  final OnOpenCardsWithoutTopicDrawer? onOpenCardsWithoutTopic;
  final Future<int?> Function()? onRefreshCountWithoutTopic;
  final Future<Map<int, int>?> Function(
    List<Topic> topics,
    List<String> languageCodes,
  ) loadTopicCounts;
  final FilterSheetAnchor sheetAnchor;
  final bool hideTopicsSection;
  final bool applyNeedsConnection;

  @override
  State<_HydratingFilterSheetHost> createState() =>
      _HydratingFilterSheetHostState();
}

class _HydratingFilterSheetHostState extends State<_HydratingFilterSheetHost> {
  late List<Topic> _topics;
  late Map<int, int> _topicCounts;
  late int? _countWithoutTopic;
  bool _stabilizeTopicOrder = true;
  FilterSheetTopicCountsRefreshNotifier? _topicCountsRefreshNotifier;

  @override
  void initState() {
    super.initState();
    _topics = List<Topic>.from(widget.initialTopics);
    _countWithoutTopic = widget.countWithoutTopic;
    final peek = FilterSheetResourceCache.instance.peekTopicCounts(
      widget.userId,
      widget.topicCountsLanguageCodes,
      widget.initialTopics,
    );
    _topicCounts = peek != null ? Map<int, int>.from(peek) : <int, int>{};
    _stabilizeTopicOrder = peek == null;
    widget.listenToTopicsProvider?.addListener(_onTopicsProviderChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_hydrateTopicCounts(topicsListChanged: false));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<FilterSheetTopicCountsRefreshNotifier>();
    if (!identical(_topicCountsRefreshNotifier, next)) {
      _topicCountsRefreshNotifier
          ?.removeListener(_onTopicCountsRefreshRequested);
      _topicCountsRefreshNotifier = next;
      _topicCountsRefreshNotifier!.addListener(_onTopicCountsRefreshRequested);
    }
  }

  @override
  void dispose() {
    _topicCountsRefreshNotifier?.removeListener(_onTopicCountsRefreshRequested);
    widget.listenToTopicsProvider?.removeListener(_onTopicsProviderChanged);
    super.dispose();
  }

  void _onTopicCountsRefreshRequested() {
    final notifier = _topicCountsRefreshNotifier;
    if (notifier == null || !notifier.appliesTo(widget.userId) || !mounted) {
      return;
    }
    unawaited(_reloadTopicCountsAfterInvalidation());
  }

  Future<void> _reloadTopicCountsAfterInvalidation() async {
    final refreshNoTopic = widget.onRefreshCountWithoutTopic;
    if (refreshNoTopic != null) {
      final count = await refreshNoTopic();
      if (mounted) {
        setState(() => _countWithoutTopic = count);
      }
    }
    await _hydrateTopicCounts(topicsListChanged: true, forceRefresh: true);
  }

  void _onTopicsProviderChanged() {
    final p = widget.listenToTopicsProvider;
    if (p == null || !mounted) return;
    setState(() {
      _topics = List<Topic>.from(widget.currentTopics?.call() ?? p.topics);
    });
    unawaited(_hydrateTopicCounts(topicsListChanged: true));
  }

  Future<void> _hydrateTopicCounts({
    required bool topicsListChanged,
    bool forceRefresh = false,
  }) async {
    final langs = widget.topicCountsLanguageCodes;
    if (langs.isEmpty) {
      if (mounted) setState(() => _stabilizeTopicOrder = false);
      return;
    }

    if (!forceRefresh) {
      final mem = FilterSheetResourceCache.instance.peekTopicCounts(
        widget.userId,
        langs,
        _topics,
      );
      if (mem != null && !topicsListChanged) {
        if (mounted) {
          setState(() {
            _topicCounts = Map<int, int>.from(mem);
            _stabilizeTopicOrder = false;
          });
        }
        return;
      }

      if (mem == null) {
        final fromDisk =
            await FilterSheetResourceCache.instance.readTopicCountsFromDisk(
          widget.userId,
          langs,
          _topics,
        );
        if (fromDisk != null && fromDisk.isNotEmpty && mounted) {
          FilterSheetResourceCache.instance.putTopicCounts(
            widget.userId,
            langs,
            _topics,
            fromDisk,
          );
          setState(() {
            _topicCounts = Map<int, int>.from(fromDisk);
            _stabilizeTopicOrder = false;
          });
          return;
        }
      }
    }

    final topics = _topics;
    final counts = await FilterSheetResourceCache.instance.fetchTopicCounts(
      widget.userId,
      langs,
      topics,
      () => widget.loadTopicCounts(topics, langs),
    );
    if (!mounted) return;
    setState(() {
      if (counts != null) _topicCounts = Map<int, int>.from(counts);
      _stabilizeTopicOrder = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final needsConnection =
        widget.applyNeedsConnection && !context.watch<ConnectivityProvider>().isOnline;
    if (widget.sheetAnchor == FilterSheetAnchor.top) {
      return FilterSheet(
        filterState: widget.filterState,
        onApplyFilters: widget.onApplyFilters,
        topics: _topics,
        isLoadingTopics: false,
        userId: widget.userId,
        searchQuery: widget.searchQuery,
        onSearchQueryChanged: widget.onSearchQueryChanged,
        scrollController: null,
        trailingContent: widget.trailingContent,
        onTrailingApplyPending: widget.onTrailingApplyPending,
        countWithoutTopic: _countWithoutTopic,
        topicCounts: _topicCounts,
        appliedCountFiltered: widget.appliedCountFiltered,
        appliedCountTotal: widget.appliedCountTotal,
        fetchCountPreview: widget.fetchCountPreview,
        hideHeaderCountsUntilFirstPreview:
            widget.hideHeaderCountsUntilFirstPreview,
        stabilizeTopicOrderUntilFreshCounts: _stabilizeTopicOrder,
        sheetAnchor: FilterSheetAnchor.top,
        topicActionsDelegate: widget.topicActionsDelegate,
        onOpenCardsWithoutTopic: widget.onOpenCardsWithoutTopic,
        hideTopicsSection: widget.hideTopicsSection,
        needsConnection: needsConnection,
      );
    }
    return DraggableSheetWrapper(
      childBuilder: (scrollController) => FilterSheet(
        filterState: widget.filterState,
        onApplyFilters: widget.onApplyFilters,
        topics: _topics,
        isLoadingTopics: false,
        userId: widget.userId,
        searchQuery: widget.searchQuery,
        onSearchQueryChanged: widget.onSearchQueryChanged,
        scrollController: scrollController,
        trailingContent: widget.trailingContent,
        onTrailingApplyPending: widget.onTrailingApplyPending,
        countWithoutTopic: _countWithoutTopic,
        topicCounts: _topicCounts,
        appliedCountFiltered: widget.appliedCountFiltered,
        appliedCountTotal: widget.appliedCountTotal,
        fetchCountPreview: widget.fetchCountPreview,
        hideHeaderCountsUntilFirstPreview:
            widget.hideHeaderCountsUntilFirstPreview,
        stabilizeTopicOrderUntilFreshCounts: _stabilizeTopicOrder,
        sheetAnchor: FilterSheetAnchor.bottom,
        topicActionsDelegate: widget.topicActionsDelegate,
        onOpenCardsWithoutTopic: widget.onOpenCardsWithoutTopic,
        hideTopicsSection: widget.hideTopicsSection,
        needsConnection: needsConnection,
      ),
    );
  }
}
