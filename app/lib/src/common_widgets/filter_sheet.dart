import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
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
  /// Currently applied match count (e.g. cards matching filters).
  final int? appliedCountFiltered;
  /// Total pool size (e.g. all user concepts).
  final int? appliedCountTotal;
  /// Debounced preview of [appliedCountFiltered] / [appliedCountTotal] for pending chips (dictionary + learn).
  final Future<({int filtered, int total})?> Function(PendingFilterSnapshot pending)? fetchCountPreview;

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

  TextEditingController? _searchController;

  Timer? _previewDebounceTimer;
  static const Duration _previewDebounceMs = Duration(milliseconds: 300);
  int _previewRequestId = 0;
  int? _previewFiltered;
  int? _previewTotal;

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
      topicIds: Set<int>.from(_pendingTopicIds ?? widget.filterState.selectedTopicIds),
      showLemmasWithoutTopic:
          _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic,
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
      _pendingTopicIds = newTopics.isNotEmpty ? currentSelected.union(newTopics) : currentSelected;
    } else {
      _pendingTopicIds = currentSelected;
    }

    _pendingShowLemmasWithoutTopic = widget.filterState.showLemmasWithoutTopic;
    
    // Initialize learning status - default to all if empty
    if (widget.filterState.selectedLearningStatus.isEmpty) {
      _pendingLearningStatus = {'new', 'due', 'practiced', 'graduated'};
    } else {
      _pendingLearningStatus = Set<String>.from(widget.filterState.selectedLearningStatus);
    }
  }

  @override
  void didUpdateWidget(FilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If topics changed (e.g., after login), re-initialize pending state
    if (oldWidget.topics != widget.topics || oldWidget.userId != widget.userId) {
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
    final textOutOfSync = controllerExists && _searchController!.text != widget.searchQuery;
    if (searchSectionVisible && queryChanged && textOutOfSync) {
      _searchController!.text = widget.searchQuery ?? '';
    }
  }

  void _applyPendingChanges() {
    // Apply all pending filter changes via callback
    widget.onApplyFilters(
      topicIds: _pendingTopicIds ?? widget.filterState.selectedTopicIds,
      showLemmasWithoutTopic: _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic,
      learningStatus: _pendingLearningStatus ?? widget.filterState.selectedLearningStatus,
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
          final displayFiltered = _previewFiltered ?? widget.appliedCountFiltered;
          final displayTotal = _previewTotal ?? widget.appliedCountTotal;
          final showCount = widget.appliedCountFiltered != null &&
              widget.appliedCountTotal != null;
          return Container(
            height: height,
            decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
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
                    const Divider(height: 1),
                    _buildLearningStatusFilter(),
                    if (widget.trailingContent != null) ...[
                      const Divider(height: 1),
                      widget.trailingContent!,
                    ],
                    // Bottom padding
                    SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!.filterSearchSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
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
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                      suffixIcon: controller.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.clear,
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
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
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopicsFilter() {
    final userTopics = widget.topics.where((topic) =>
        widget.userId != null && topic.createdByUserId == widget.userId).toList();
    final borrowedTopics = widget.topics.where((topic) {
      if (widget.userId == null) return false;
      return topic.createdByUserId != widget.userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    final allTopicIds = widget.topics.map((t) => t.id).toSet();

    if (widget.isLoadingTopics) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildVerticalTitle(AppLocalizations.of(context)!.filterTopicsSectionLabel),
            const SizedBox(width: 8),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          ],
        ),
      );
    }
    if (allTopicIds.isEmpty && (widget.countWithoutTopic == null || widget.countWithoutTopic! == 0)) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildVerticalTitle(AppLocalizations.of(context)!.filterTopicsSectionLabel),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Text(
                  AppLocalizations.of(context)!.filterNoTopicsAvailable,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final hasNoTopicChip = widget.countWithoutTopic != null && widget.countWithoutTopic! > 0;
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentTopicIds = _pendingTopicIds ?? widget.filterState.selectedTopicIds;
        final noTopicOn = _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic;
        final allTopicsSelected = allTopicIds.isNotEmpty &&
            allTopicIds.every((id) => currentTopicIds.contains(id));
        // "All on" = all topic chips + No topic chip (when present)
        final allSelected = allTopicsSelected &&
            (!hasNoTopicChip || noTopicOn);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!.filterTopicsSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...userTopics.map((topic) {
                      final isSelected = currentTopicIds.contains(topic.id);
                      return _buildFilterChip(
                        key: ValueKey('topic_${topic.id}'),
                        label: _capitalizeWords(topic.name),
                        icon: topic.icon,
                        isSelected: isSelected,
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
                      );
                    }),
                    ...borrowedTopics.map((topic) {
                      final isSelected = currentTopicIds.contains(topic.id);
                      return _buildFilterChip(
                        key: ValueKey('borrowed_topic_${topic.id}'),
                        label: _capitalizeWords(topic.name),
                        icon: topic.icon,
                        isSelected: isSelected,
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
                      );
                    }),
                    if (widget.countWithoutTopic != null && widget.countWithoutTopic! > 0)
                      _buildFilterChip(
                        key: const ValueKey('filter_no_topic'),
                        label: widget.countWithoutTopic! > 1
                            ? '${AppLocalizations.of(context)!.filterNoTopicChip} (${widget.countWithoutTopic})'
                            : AppLocalizations.of(context)!.filterNoTopicChip,
                        isSelected: _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic,
                        onTap: () {
                          setMenuState(() {
                            final current = _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic;
                            _pendingShowLemmasWithoutTopic = !current;
                          });
                          _afterPendingChanged();
                        },
                      ),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          final currentSet = Set<int>.from(currentTopicIds);
                          if (allSelected) {
                            currentSet.removeAll(allTopicIds);
                            _pendingTopicIds = currentSet;
                            if (hasNoTopicChip) _pendingShowLemmasWithoutTopic = false;
                          } else {
                            currentSet.addAll(allTopicIds);
                            _pendingTopicIds = currentSet;
                            if (hasNoTopicChip) _pendingShowLemmasWithoutTopic = true;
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
      });
    }

  Widget _buildLearningStatusFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentStatus = _pendingLearningStatus ?? widget.filterState.selectedLearningStatus;
        final allStatuses = {'new', 'due', 'practiced', 'graduated'};
        final allSelected = currentStatus.length == allStatuses.length &&
            currentStatus.containsAll(allStatuses);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!.filterStatusSectionLabel),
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
                      label: AppLocalizations.of(context)!.filterStatusGraduated,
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
                            _pendingLearningStatus = Set<String>.from(allStatuses);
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

  Widget _buildVerticalTitle(String title) {
    return RotatedBox(
      quarterTurns: -1, // 90 degrees counter-clockwise for vertical text reading top to bottom
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
        ),
      ),
    );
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
          allSelected ? AppLocalizations.of(context)!.filterAllOff : AppLocalizations.of(context)!.filterAllOn,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: isDisabled
                ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)
                : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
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
        constraints: minWidth != null ? BoxConstraints(minWidth: minWidth) : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isDisabled
              ? Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
              : isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDisabled
                ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.1)
                : isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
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
                      ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  color: isDisabled
                      ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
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
  int? appliedCountFiltered,
  int? appliedCountTotal,
  Future<({int filtered, int total})?> Function(PendingFilterSnapshot pending)? fetchCountPreview,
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
        appliedCountFiltered: appliedCountFiltered,
        appliedCountTotal: appliedCountTotal,
        fetchCountPreview: fetchCountPreview,
      ),
    ),
  );
}
