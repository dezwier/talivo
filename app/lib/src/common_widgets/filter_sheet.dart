import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'filter_interface.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Generic bottom sheet widget for filtering concepts
class FilterSheet extends StatefulWidget {
  final FilterState filterState;
  final FilterUpdateCallback onApplyFilters;
  final List<Topic> topics;
  final bool isLoadingTopics;
  final List<int> availableBins; // Available Leitner bins for the user
  final int? userId; // User ID for determining available bins
  final int maxBins; // Maximum number of bins (from User.leitner_max_bins)
  /// When set, shows a "Search" section at the top with a text field.
  final String? searchQuery;
  final ValueChanged<String>? onSearchQueryChanged;
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  const FilterSheet({
    super.key,
    required this.filterState,
    required this.onApplyFilters,
    required this.topics,
    this.isLoadingTopics = false,
    this.availableBins = const [],
    this.userId,
    this.maxBins = 7, // Default to 7 if not provided
    this.searchQuery,
    this.onSearchQueryChanged,
    this.scrollController,
  });

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  // Pending filter changes - only applied when drawer is closed
  Set<int>? _pendingTopicIds;
  bool? _pendingShowLemmasWithoutTopic;
  bool? _pendingHasImages;
  bool? _pendingHasNoImages;
  bool? _pendingHasAudio;
  bool? _pendingHasNoAudio;
  bool? _pendingIsComplete;
  bool? _pendingIsIncomplete;
  Set<int>? _pendingLeitnerBins;
  Set<String>? _pendingLearningStatus;

  TextEditingController? _searchController;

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
  }

  @override
  void dispose() {
    _searchController?.dispose();
    super.dispose();
  }

  void _initializePendingState() {
    // Initialize pending changes with current filter state
    // Get MY TOPICS and BORROWED TOPICS separately
    final userTopics = widget.topics.where((topic) => 
      widget.userId != null && topic.createdByUserId == widget.userId
    ).toList();
    final borrowedTopics = widget.topics.where((topic) {
      if (widget.userId == null) return false;
      return topic.createdByUserId != widget.userId && 
             (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    
    final allMyTopicIds = userTopics.map((t) => t.id).toSet();
    final allBorrowedTopicIds = borrowedTopics.map((t) => t.id).toSet();
    final allRelevantTopicIds = allMyTopicIds.union(allBorrowedTopicIds);
    
    // Initialize topics - if empty, select all MY TOPICS and BORROWED TOPICS by default
    if (widget.filterState.selectedTopicIds.isEmpty && allRelevantTopicIds.isNotEmpty) {
      // If no topics selected, select all MY TOPICS and BORROWED TOPICS (default "all on")
      _pendingTopicIds = allRelevantTopicIds;
    } else {
      // Preserve user's explicit filter choice
      final currentSelected = Set<int>.from(widget.filterState.selectedTopicIds);
      
      // Only add new topics if ALL currently available topics are selected
      // This means user wants everything, so new topics should be auto-enabled
      // If user has disabled some topics, preserve exact selection
      final allCurrentlySelected = allRelevantTopicIds.isNotEmpty && 
                                    currentSelected.length >= allRelevantTopicIds.length &&
                                    allRelevantTopicIds.every((id) => currentSelected.contains(id));
      
      if (allCurrentlySelected) {
        // All available topics are selected, so add any new ones that appeared
        final newTopics = allRelevantTopicIds.difference(currentSelected);
        if (newTopics.isNotEmpty) {
          _pendingTopicIds = currentSelected.union(newTopics);
        } else {
          _pendingTopicIds = currentSelected;
        }
      } else {
        // User has explicitly disabled some topics - preserve exact selection
        _pendingTopicIds = currentSelected;
      }
    }
    
    _pendingShowLemmasWithoutTopic = widget.filterState.showLemmasWithoutTopic;
    _pendingHasImages = widget.filterState.hasImages;
    _pendingHasNoImages = widget.filterState.hasNoImages;
    _pendingHasAudio = widget.filterState.hasAudio;
    _pendingHasNoAudio = widget.filterState.hasNoAudio;
    _pendingIsComplete = widget.filterState.isComplete;
    _pendingIsIncomplete = widget.filterState.isIncomplete;
    
    // Initialize Leitner bins - if empty, select all bins the user has cards for (availableBins)
    if (widget.filterState.selectedLeitnerBins.isEmpty) {
      _pendingLeitnerBins = widget.availableBins.isNotEmpty
          ? Set<int>.from(widget.availableBins)
          : <int>{};
    } else {
      _pendingLeitnerBins = Set<int>.from(widget.filterState.selectedLeitnerBins);
    }
    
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
    // Use pending values if set, otherwise fall back to current filter state
    // This ensures all filters are explicitly passed and topic selection doesn't affect other filters
    widget.onApplyFilters(
      topicIds: _pendingTopicIds ?? widget.filterState.selectedTopicIds,
      showLemmasWithoutTopic: _pendingShowLemmasWithoutTopic ?? widget.filterState.showLemmasWithoutTopic,
      hasImages: _pendingHasImages ?? widget.filterState.hasImages,
      hasNoImages: _pendingHasNoImages ?? widget.filterState.hasNoImages,
      hasAudio: _pendingHasAudio ?? widget.filterState.hasAudio,
      hasNoAudio: _pendingHasNoAudio ?? widget.filterState.hasNoAudio,
      isComplete: _pendingIsComplete ?? widget.filterState.isComplete,
      isIncomplete: _pendingIsIncomplete ?? widget.filterState.isIncomplete,
      leitnerBins: _pendingLeitnerBins ?? widget.filterState.selectedLeitnerBins,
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
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = widget.scrollController != null
              ? constraints.maxHeight
              : MediaQuery.of(context).size.height * 0.9;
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
                children: [
                  Text(
                    'Filters',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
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
                    _buildIncludeWithFilter(),
                    const Divider(height: 1),
                    _buildTopicsFilter(),
                    if (widget.availableBins.isNotEmpty) ...[
                      const Divider(height: 1),
                      _buildLeitnerBinsFilter(),
                    ],
                    const Divider(height: 1),
                    _buildLearningStatusFilter(),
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
              _buildVerticalTitle('SEARCH'),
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
                    },
                    decoration: InputDecoration(
                      hintText: 'Search...',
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

  Widget _buildIncludeWithFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentHasImages = _pendingHasImages ?? widget.filterState.hasImages;
        final currentHasNoImages = _pendingHasNoImages ?? widget.filterState.hasNoImages;
        final currentHasAudio = _pendingHasAudio ?? widget.filterState.hasAudio;
        final currentHasNoAudio = _pendingHasNoAudio ?? widget.filterState.hasNoAudio;
        final currentIsComplete = _pendingIsComplete ?? widget.filterState.isComplete;
        final currentIsIncomplete = _pendingIsIncomplete ?? widget.filterState.isIncomplete;
        final allSelected = currentHasImages && currentHasNoImages && 
            currentHasAudio && currentHasNoAudio && 
            currentIsComplete && currentIsIncomplete;
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle('INCLUDE'),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterChip(
                      key: const ValueKey('filter_has_images'),
                      label: 'Image',
                      isSelected: currentHasImages,
                      onTap: () {
                        setMenuState(() {
                          _pendingHasImages = !currentHasImages;
                        });
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_no_images'),
                      label: 'No Image',
                      isSelected: currentHasNoImages,
                      onTap: () {
                        setMenuState(() {
                          _pendingHasNoImages = !currentHasNoImages;
                        });
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_has_audio'),
                      label: 'Audio',
                      isSelected: currentHasAudio,
                      onTap: () {
                        setMenuState(() {
                          _pendingHasAudio = !currentHasAudio;
                        });
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_no_audio'),
                      label: 'No Audio',
                      isSelected: currentHasNoAudio,
                      onTap: () {
                        setMenuState(() {
                          _pendingHasNoAudio = !currentHasNoAudio;
                        });
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_complete'),
                      label: 'Complete',
                      isSelected: currentIsComplete,
                      onTap: () {
                        setMenuState(() {
                          _pendingIsComplete = !currentIsComplete;
                        });
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_incomplete'),
                      label: 'Incomplete',
                      isSelected: currentIsIncomplete,
                      onTap: () {
                        setMenuState(() {
                          _pendingIsIncomplete = !currentIsIncomplete;
                        });
                      },
                    ),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          final newValue = !allSelected;
                          _pendingHasImages = newValue;
                          _pendingHasNoImages = newValue;
                          _pendingHasAudio = newValue;
                          _pendingHasNoAudio = newValue;
                          _pendingIsComplete = newValue;
                          _pendingIsIncomplete = newValue;
                        });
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

  Widget _buildTopicsFilter() {
    final userTopics = widget.topics.where((topic) =>
        widget.userId != null && topic.createdByUserId == widget.userId).toList();
    final borrowedTopics = widget.topics.where((topic) {
      if (widget.userId == null) return false;
      return topic.createdByUserId != widget.userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    final allRelevantTopicIds =
        userTopics.map((t) => t.id).toSet().union(borrowedTopics.map((t) => t.id).toSet());

    if (widget.isLoadingTopics) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildVerticalTitle('TOPICS'),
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
    if (allRelevantTopicIds.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildVerticalTitle('TOPICS'),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Text(
                  'No topics available',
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

    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentTopicIds = _pendingTopicIds ?? widget.filterState.selectedTopicIds;
        final allSelected = allRelevantTopicIds.isNotEmpty &&
            allRelevantTopicIds.every((id) => currentTopicIds.contains(id));
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle('TOPICS'),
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
                        },
                      );
                    }),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          final currentSet = Set<int>.from(currentTopicIds);
                          if (allSelected) {
                            currentSet.removeAll(allRelevantTopicIds);
                            _pendingTopicIds = currentSet;
                          } else {
                            currentSet.addAll(allRelevantTopicIds);
                            _pendingTopicIds = currentSet;
                          }
                        });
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

  Widget _buildLeitnerBinsFilter() {
    // Only called when widget.availableBins.isNotEmpty (BINS section shown conditionally)
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentBins = _pendingLeitnerBins ?? widget.filterState.selectedLeitnerBins;
        final allBins = List<int>.from(widget.availableBins);
        final allBinsSet = allBins.toSet();
        
        // Check if all bins are selected
        final allBinsSelected = allBinsSet.isNotEmpty && 
            currentBins.length == allBinsSet.length &&
            currentBins.containsAll(allBinsSet);
        
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle('BINS'),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...allBins.map((bin) {
                          final isSelected = currentBins.contains(bin);
                          return _buildFilterChip(
                            key: ValueKey('bin_$bin'),
                            label: bin.toString(),
                            isSelected: isSelected,
                            minWidth: 28,
                            onTap: () {
                              setMenuState(() {
                                final newSet = Set<int>.from(currentBins);
                                if (isSelected) {
                                  newSet.remove(bin);
                                } else {
                                  newSet.add(bin);
                                }
                                _pendingLeitnerBins = newSet;
                              });
                            },
                          );
                        }),
                        _buildAllOnButton(
                          allSelected: allBinsSelected,
                          onPressed: () {
                            setMenuState(() {
                              if (allBinsSelected) {
                                _pendingLeitnerBins = <int>{};
                              } else {
                                _pendingLeitnerBins = Set<int>.from(allBinsSet);
                              }
                            });
                          },
                        ),
                      ],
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
              _buildVerticalTitle('STATUS'),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterChip(
                      key: const ValueKey('filter_status_new'),
                      label: 'New',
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
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_practiced'),
                      label: 'Learning',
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
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_graduated'),
                      label: 'Graduated',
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
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_due'),
                      label: 'Due',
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
          allSelected ? 'All Off' : 'All On',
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
  List<int> availableBins = const [],
  int? userId,
  int maxBins = 7, // Default to 7 if not provided
  String? searchQuery,
  ValueChanged<String>? onSearchQueryChanged,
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
        availableBins: availableBins,
        userId: userId,
        maxBins: maxBins,
        searchQuery: searchQuery,
        onSearchQueryChanged: onSearchQueryChanged,
        scrollController: scrollController,
      ),
    ),
  );
}
