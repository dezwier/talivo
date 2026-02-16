import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/section_pagination_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Generic section card widget for displaying paginated lists
/// Similar to TopicSectionCard but works with any type of items
/// Supports both client-side and server-side pagination, or show more/show less (like TopicSectionCard).
class SectionCard<T> extends StatefulWidget {
  final String title;
  final List<T> items;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final bool isLoading;
  final Widget? headerWidget; // Optional widget to show above items (e.g., time frame selector)
  final VoidCallback? onCreateAction; // Optional action button (e.g., "Create" button)
  final bool showVerticalTitle; // Whether to show the vertical title column
  /// Optional icon shown in the vertical title (e.g. same as day chart metric buttons).
  final IconData? titleIcon;

  /// When set, use show more/show less instead of pagination: show first [initialVisibleCount]
  /// items, then "Show all" / "Show less" to expand/collapse. Same pattern as TopicSectionCard.
  final int? initialVisibleCount;

  // Server-side pagination support (ignored when [initialVisibleCount] is set)
  final int? currentPage; // If provided, uses server-side pagination
  final int? totalItems; // Total items for server-side pagination
  final ValueChanged<int>? onPageChanged; // Callback when page changes (for server-side)
  final int itemsPerPage; // Items per page for pagination display (default 5)

  const SectionCard({
    super.key,
    required this.title,
    required this.items,
    required this.itemBuilder,
    this.isLoading = false,
    this.headerWidget,
    this.onCreateAction,
    this.showVerticalTitle = true,
    this.titleIcon,
    this.initialVisibleCount,
    this.currentPage,
    this.totalItems,
    this.onPageChanged,
    this.itemsPerPage = 5,
  });

  @override
  State<SectionCard<T>> createState() => _SectionCardState<T>();
}

class _SectionCardState<T> extends State<SectionCard<T>> {
  int _clientPage = 1;
  bool _showAll = false;

  bool get _useShowMoreLess => widget.initialVisibleCount != null;
  bool get _isServerSidePagination => !_useShowMoreLess &&
      widget.currentPage != null &&
      widget.totalItems != null;
  int get _currentPage => _isServerSidePagination ? widget.currentPage! : _clientPage;
  int get _totalItems => _isServerSidePagination ? widget.totalItems! : widget.items.length;
  int get _totalPages => _totalItems <= widget.itemsPerPage
      ? 0
      : (_totalItems / widget.itemsPerPage).ceil();

  @override
  void didUpdateWidget(SectionCard<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isServerSidePagination && oldWidget.items.length != widget.items.length) {
      final validatedPage =
          SectionPaginationHelper.validatePage(_clientPage, widget.items.length);
      if (validatedPage != _clientPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _clientPage = validatedPage;
            });
          }
        });
      }
    }
  }

  void _previousPage() {
    if (_currentPage > 1) {
      if (_isServerSidePagination) {
        widget.onPageChanged?.call(_currentPage - 1);
      } else {
        setState(() {
          _clientPage--;
        });
      }
    }
  }

  void _nextPage() {
    final totalPages = _totalPages;
    if (_currentPage < totalPages) {
      if (_isServerSidePagination) {
        widget.onPageChanged?.call(_currentPage + 1);
      } else {
        setState(() {
          _clientPage++;
        });
      }
    }
  }

  Widget _buildVerticalTitle(BuildContext context, String title) {
    final textWidget = RotatedBox(
      quarterTurns: -1,
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
      ),
    );
    final iconColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    if (widget.titleIcon != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          textWidget,
          const SizedBox(height: 6),
          RotatedBox(
            quarterTurns: -1,
            child: Icon(widget.titleIcon!, size: 14, color: iconColor),
          ),
        ],
      );
    }
    return textWidget;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12.0),
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    // Display items: show-more-less, server-side pagination, or client-side pagination
    final int initialCount = widget.initialVisibleCount ?? 0;
    final showExpandCollapse = _useShowMoreLess &&
        widget.items.length > initialCount;
    final displayItems = _useShowMoreLess
        ? (showExpandCollapse && !_showAll
            ? widget.items.take(initialCount).toList()
            : widget.items)
        : (_isServerSidePagination
            ? widget.items
            : SectionPaginationHelper.getPaginatedItems(
                widget.items, _currentPage));

    // Only validate page for client-side pagination
    if (!_useShowMoreLess && !_isServerSidePagination) {
      final validatedPage =
          SectionPaginationHelper.validatePage(_currentPage, widget.items.length);
      if (validatedPage != _currentPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _clientPage = validatedPage;
            });
          }
        });
      }
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showVerticalTitle)
            Padding(
              padding: const EdgeInsets.only(left: 16.0, top: 16.0, bottom: 12.0),
              child: SizedBox(
                width: 20,
                child: _buildVerticalTitle(context, widget.title),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header widget (e.g., time frame selector)
                if (widget.headerWidget != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
                    child: widget.headerWidget!,
                  ),
                ],
                // Items list with dividers
                ...displayItems.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  return Column(
                    children: [
                      if (index > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                      widget.itemBuilder(context, item, index),
                    ],
                  );
                }).toList(),
                // Show more / Show less (when initialVisibleCount is set) or pagination
                if (displayItems.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  if (showExpandCollapse)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 10.0),
                      child: Center(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _showAll = !_showAll;
                              });
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                _showAll ? AppLocalizations.of(context)!.topicsShowLess : AppLocalizations.of(context)!.topicsShowAll,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (!_useShowMoreLess)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 0, 12.0, 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: SectionPaginationWidget(
                              currentPage: _currentPage,
                              totalItems: _totalItems,
                              itemsPerPage: widget.itemsPerPage,
                              onPrevious: _previousPage,
                              onNext: _nextPage,
                            ),
                          ),
                          if (widget.onCreateAction != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 12.0),
                              child: TextButton.icon(
                                onPressed: widget.onCreateAction,
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Create'),
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
