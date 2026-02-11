import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Callback type for when Leitner config is updated (Fibonacci only, no bin cap).
typedef LeitnerConfigUpdatedCallback = void Function(int intervalStartHours);

/// Widget displaying information about Leitner bins in a bottom sheet drawer.
class LeitnerInfoDrawer extends StatefulWidget {
  final int userId;
  final int intervalStartHours;
  final VoidCallback? onRefresh;
  final LeitnerConfigUpdatedCallback? onConfigUpdated;

  const LeitnerInfoDrawer({
    super.key,
    required this.userId,
    required this.intervalStartHours,
    this.onRefresh,
    this.onConfigUpdated,
  });

  @override
  State<LeitnerInfoDrawer> createState() => _LeitnerInfoDrawerState();
}

class _LeitnerInfoDrawerState extends State<LeitnerInfoDrawer> {
  // Callback to update modal state (for delete confirmation)
  StateSetter? _modalStateSetter;
  late final DraggableScrollableController _sheetController;

  // Delete data confirmation state
  bool _showDeleteConfirmation = false;
  bool _isDeletingData = false;

  @override
  void initState() {
    super.initState();
    _sheetController = DraggableScrollableController();
    _sheetController.addListener(_onSheetSizeChanged);
  }

  @override
  void dispose() {
    _sheetController.removeListener(_onSheetSizeChanged);
    _sheetController.dispose();
    super.dispose();
  }

  void _onSheetSizeChanged() {
    if (!mounted) return;
    // Only pop when the sheet has settled at the bottom (after user released).
    // With snap: true, on release the sheet animates to either min or max.
    if (_sheetController.size <= 0.25) {
      _sheetController.removeListener(_onSheetSizeChanged);
      Navigator.of(context).pop();
    }
  }

  /// Calculate Fibonacci interval for a given bin number
  int _calculateFibonacciInterval(int binNumber, int intervalStartHours) {
    if (binNumber <= 0) return intervalStartHours;
    if (binNumber == 1) return intervalStartHours;
    if (binNumber == 2) return intervalStartHours;
    
    int fibPrev = intervalStartHours;
    int fibCurr = intervalStartHours;
    
    for (int i = 3; i <= binNumber; i++) {
      final fibNext = fibPrev + fibCurr;
      fibPrev = fibCurr;
      fibCurr = fibNext;
    }
    
    return fibCurr;
  }

  /// Format hours to a human-readable string with 2 most significant intervals
  String _formatInterval(int hours) {
    final parts = <String>[];
    
    // Calculate all time units
    final totalMonths = hours ~/ 720;
    final remainingAfterMonths = hours % 720;
    final totalWeeks = remainingAfterMonths ~/ 168;
    final remainingAfterWeeks = remainingAfterMonths % 168;
    final totalDays = remainingAfterWeeks ~/ 24;
    final remainingHours = remainingAfterWeeks % 24;
    
    // Add the 2 most significant non-zero units
    if (totalMonths > 0) {
      parts.add('$totalMonths ${totalMonths == 1 ? 'month' : 'months'}');
      if (parts.length < 2 && totalWeeks > 0) {
        parts.add('$totalWeeks ${totalWeeks == 1 ? 'week' : 'weeks'}');
      } else if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else if (totalWeeks > 0) {
      parts.add('$totalWeeks ${totalWeeks == 1 ? 'week' : 'weeks'}');
      if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else if (totalDays > 0) {
      parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else {
      // Only hours
      parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
    }
    
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(
      builder: (context, setModalState) {
        // Store modal state setter for later use
        _modalStateSetter = setModalState;
        return DraggableScrollableSheet(
          controller: _sheetController,
          initialChildSize: 0.9,
          minChildSize: 0.25,
          maxChildSize: 0.9,
          snap: true,
          builder: (context, scrollController) => Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                // Header with title
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'About Leitner Bins',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Content
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // What is Leitner system
                        Text(
                          'What is the Leitner System?',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'The Leitner System is a spaced repetition learning method. Cards are organized into bins based on how well you know them. When you answer correctly, cards move to higher bins with longer review intervals. When you answer incorrectly, cards move to lower bins for more frequent review.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        // How it works (before review intervals)
                        Text(
                          'How It Works',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '• Newly learned cards start in bin 1\n'
                          '• Correct answers move cards to the next bin\n'
                          '• Incorrect answers move cards down 2 bins (min. bin 1)\n'
                          '• Higher bins have longer review intervals, see below',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        // Review intervals: show bins 1 to 10 (Fibonacci only)
                        Text(
                          'Review Intervals (bins 1–10)',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...List.generate(15, (index) {
                          final binNumber = index + 1;
                          final intervalHours = _calculateFibonacciInterval(binNumber, widget.intervalStartHours);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Bin $binNumber',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  _formatInterval(intervalHours),
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Helper function to show the Leitner info drawer
void showLeitnerInfoDrawer({
  required BuildContext context,
  required int userId,
  required int intervalStartHours,
  VoidCallback? onRefresh,
  LeitnerConfigUpdatedCallback? onConfigUpdated,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => LeitnerInfoDrawer(
      userId: userId,
      intervalStartHours: intervalStartHours,
      onRefresh: onRefresh,
      onConfigUpdated: onConfigUpdated,
    ),
  );
}

