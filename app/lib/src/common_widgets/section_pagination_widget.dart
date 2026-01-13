import 'package:flutter/material.dart';

/// A reusable pagination widget for section lists
/// Shows Previous/Next buttons and page indicator
/// Hides pagination when there are 5 or fewer items
class SectionPaginationWidget extends StatelessWidget {
  final int currentPage;
  final int totalItems;
  final int itemsPerPage;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const SectionPaginationWidget({
    super.key,
    required this.currentPage,
    required this.totalItems,
    this.itemsPerPage = 5,
    this.onPrevious,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final totalPages = totalItems <= itemsPerPage 
        ? 0 
        : (totalItems / itemsPerPage).ceil();

    // Hide pagination when there are 5 or less items
    if (totalPages <= 1) {
      return const SizedBox.shrink();
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: currentPage > 1 ? onPrevious : null,
          icon: const Icon(Icons.chevron_left),
          iconSize: 20,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 8),
        Text(
          'Page $currentPage of $totalPages',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: currentPage < totalPages ? onNext : null,
          icon: const Icon(Icons.chevron_right),
          iconSize: 20,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      ],
    );
  }
}

/// Helper class to manage pagination state and calculations
class SectionPaginationHelper {
  static const int itemsPerPage = 5;

  /// Calculate total pages
  static int calculateTotalPages(int totalItems) {
    if (totalItems <= itemsPerPage) return 0;
    return (totalItems / itemsPerPage).ceil();
  }

  /// Get paginated items for a given page
  static List<T> getPaginatedItems<T>(List<T> items, int currentPage) {
    if (items.isEmpty) return <T>[];
    
    final totalPages = calculateTotalPages(items.length);
    if (totalPages == 0) return items; // Show all if 5 or less
    
    final startIndex = (currentPage - 1) * itemsPerPage;
    final endIndex = (startIndex + itemsPerPage).clamp(0, items.length);
    
    return items.sublist(
      startIndex.clamp(0, items.length),
      endIndex,
    );
  }

  /// Validate and adjust page number if needed
  static int validatePage(int currentPage, int totalItems) {
    final totalPages = calculateTotalPages(totalItems);
    if (totalPages == 0) return 1;
    if (currentPage > totalPages) return totalPages;
    if (currentPage < 1) return 1;
    return currentPage;
  }
}
