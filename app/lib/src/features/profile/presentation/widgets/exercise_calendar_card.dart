import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_tooltip.dart';

/// Widget displaying a full year calendar heatmap showing exercise time per day.
/// When [practiceDaily] is provided (e.g. from ProfileController), the card uses it
/// and does not fetch; otherwise it loads from the API (e.g. public profile view).
class ExerciseCalendarCard extends StatefulWidget {
  final int userId;
  final ProfileFilter? filterState;
  final int? maxBins;
  final String? userCreatedAt; // User account creation date (ISO 8601 string)
  final int dailyGoal; // Daily training goal in minutes
  final int? maxMonthsPerRow; // Optional limit on months per row
  final double? horizontalMargin; // Horizontal margin for the card
  final bool
      usePublicEndpoint; // Whether to use public endpoint (for viewing other users' data)
  final bool
      showDailyGoalSelector; // Whether to show the daily goal dropdown selector
  /// When non-null, use this data instead of fetching (avoids duplicate API call).
  final PracticeDaily? practiceDaily;

  /// The parent is still loading [practiceDaily]: the grid pulses in place and
  /// the card does not fetch on its own.
  final bool isLoading;

  const ExerciseCalendarCard({
    super.key,
    required this.userId,
    this.filterState,
    this.maxBins,
    this.userCreatedAt,
    required this.dailyGoal,
    this.maxMonthsPerRow,
    this.horizontalMargin,
    this.usePublicEndpoint =
        false, // Default to false (use authenticated endpoint)
    this.showDailyGoalSelector =
        true, // Default to true (show dropdown in profile screen)
    this.practiceDaily,
    this.isLoading = false,
  });

  @override
  State<ExerciseCalendarCard> createState() => ExerciseCalendarCardState();
}

class ExerciseCalendarCardState extends State<ExerciseCalendarCard> {
  static const _gold = Color.fromARGB(255, 223, 175, 17);

  late int _selectedYear;
  Map<String, int> _dailyMinutes = {}; // date (YYYY-MM-DD) -> total minutes
  String? _error;
  OverlayEntry? _dayTooltipEntry;
  Timer? _dayTooltipTimer;

  /// Public method to refresh calendar data (no-op when using [practiceDaily] from parent).
  void refreshCalendar() {
    if (widget.practiceDaily == null) {
      _loadCalendarData();
    }
  }

  /// Keeps selected year plus adjacent years so full-week (gold) works for boundary weeks (e.g. Dec 29–Jan 4).
  static Map<String, int> _dailyMinutesFromPracticeDaily(
    PracticeDaily? practiceDaily,
    int selectedYear,
  ) {
    if (practiceDaily == null) return {};
    final dailyMinutes = <String, int>{};
    for (final langData in practiceDaily.languageData) {
      for (final dailyData in langData.dailyData) {
        final date = dailyData.date;
        final minutes = dailyData.count;
        try {
          final dateTime = DateTime.parse(date);
          final y = dateTime.year;
          if (y >= selectedYear - 1 && y <= selectedYear + 1) {
            dailyMinutes[date] = (dailyMinutes[date] ?? 0) + minutes;
          }
        } catch (_) {}
      }
    }
    return dailyMinutes;
  }

  @override
  void initState() {
    super.initState();
    final currentYear = DateTime.now().year;
    int startYear = currentYear;
    if (widget.userCreatedAt != null && widget.userCreatedAt!.isNotEmpty) {
      try {
        final createdAt = DateTime.parse(widget.userCreatedAt!);
        startYear = createdAt.year;
      } catch (_) {}
    }
    _selectedYear = currentYear >= startYear ? currentYear : startYear;
    if (widget.practiceDaily != null) {
      _dailyMinutes =
          _dailyMinutesFromPracticeDaily(widget.practiceDaily, _selectedYear);
    } else if (!widget.isLoading) {
      _loadCalendarData();
    }
  }

  @override
  void didUpdateWidget(ExerciseCalendarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final useProvidedData = widget.practiceDaily != null;
    if (useProvidedData) {
      setState(() {
        _dailyMinutes = _dailyMinutesFromPracticeDaily(
          widget.practiceDaily,
          _selectedYear,
        );
        _error = null;
      });
    } else if (widget.isLoading) {
      return;
    } else if (oldWidget.isLoading ||
        oldWidget.userId != widget.userId ||
        oldWidget.dailyGoal != widget.dailyGoal ||
        oldWidget.usePublicEndpoint != widget.usePublicEndpoint) {
      _loadCalendarData();
    }
  }

  @override
  void dispose() {
    _hideDayTooltip();
    super.dispose();
  }

  Future<void> _loadCalendarData() async {
    if (_error != null) {
      setState(() => _error = null);
    }

    try {
      // Always show everything (no filters, use defaults) in profile page
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: widget.userId,
        usePublicEndpoint: widget
            .usePublicEndpoint, // Use public endpoint if viewing other user's data
        metricType: 'time',
      );

      if (practiceDailyResult['success'] == true) {
        final practiceDaily = practiceDailyResult['data'] as PracticeDaily;

        // Aggregate minutes across all languages for each date.
        // Include selected year ± 1 so full-week (gold) works for boundary weeks (e.g. Dec 29–Jan 4).
        final dailyMinutes = <String, int>{};
        for (final langData in practiceDaily.languageData) {
          for (final dailyData in langData.dailyData) {
            final date = dailyData.date;
            final minutes =
                dailyData.count; // count is minutes when metricType is 'time'
            try {
              final dateTime = DateTime.parse(date);
              final y = dateTime.year;
              if (y >= _selectedYear - 1 && y <= _selectedYear + 1) {
                dailyMinutes[date] = (dailyMinutes[date] ?? 0) + minutes;
              }
            } catch (_) {}
          }
        }

        if (mounted) {
          setState(() {
            _dailyMinutes = dailyMinutes;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = toFriendlyNetworkMessage(
              practiceDailyResult['message'] ?? 'Failed to load calendar data',
              fallback: 'Could not load calendar data. Please try again.',
            );
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = toFriendlyNetworkMessage(
            e,
            fallback: 'Could not load calendar data. Please try again.',
          );
        });
      }
    }
  }

  void _onYearChanged(int newYear) {
    setState(() {
      _selectedYear = newYear;
    });
    if (widget.practiceDaily != null) {
      setState(() {
        _dailyMinutes = _dailyMinutesFromPracticeDaily(
          widget.practiceDaily,
          _selectedYear,
        );
      });
    } else {
      _loadCalendarData();
    }
  }

  double _getDailyMinutesRatio(int minutes, bool isFuture) {
    if (isFuture || minutes <= 0) return 0;
    final safeDailyGoal = widget.dailyGoal > 0 ? widget.dailyGoal : 10;
    return (minutes / safeDailyGoal).clamp(0.0, 1.0);
  }

  Color _getColorForDay(BuildContext context, int minutes, bool isFuture) {
    final ratio = _getDailyMinutesRatio(minutes, isFuture);
    if (ratio == 0) return Colors.transparent;
    return _gold.withValues(alpha: ratio);
  }

  bool _isFutureDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return date.isAfter(today);
  }

  void _hideDayTooltip() {
    _dayTooltipTimer?.cancel();
    _dayTooltipTimer = null;
    _dayTooltipEntry?.remove();
    _dayTooltipEntry = null;
  }

  void _showDayLearningTime(
    DateTime date,
    int minutes,
    TapDownDetails tapDetails,
  ) {
    final locale = Localizations.localeOf(context);
    final localeString =
        locale.countryCode != null && locale.countryCode!.isNotEmpty
            ? '${locale.languageCode}_${locale.countryCode}'
            : locale.languageCode;
    final formattedDate = DateFormat.yMMMMd(localeString).format(date);
    final localizedMinutes =
        AppLocalizations.of(context)!.commonMinutesShort(minutes.toString());
    final overlay = Overlay.of(context, rootOverlay: true);
    final tapPosition = tapDetails.globalPosition;
    final media = MediaQuery.of(context);
    final padding = media.padding;
    final maxTooltipWidth =
        (media.size.width - padding.horizontal - 16).clamp(96.0, 280.0);

    _hideDayTooltip();
    _dayTooltipEntry = OverlayEntry(
      builder: (overlayContext) {
        final scheme = Theme.of(overlayContext).colorScheme;
        return Positioned.fill(
          child: Padding(
            padding: padding,
            child: IgnorePointer(
              child: CustomSingleChildLayout(
                delegate: ExerciseCalendarTooltipLayoutDelegate(
                  target: Offset(
                    tapPosition.dx - padding.left,
                    tapPosition.dy - padding.top,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxTooltipWidth),
                    child: Container(
                      key: const ValueKey<String>('exercise-calendar-tooltip'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.inverseSurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$formattedDate · $localizedMinutes',
                        textAlign: TextAlign.center,
                        style: Theme.of(overlayContext)
                            .textTheme
                            .labelSmall
                            ?.copyWith(
                              color: scheme.onInverseSurface,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_dayTooltipEntry!);
    _dayTooltipTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      _hideDayTooltip();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin ?? 16.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppLocalizations.of(context)!.profileExerciseCalendar,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Row(
                  children: [
                    if (widget.showDailyGoalSelector) ...[
                      _buildDailyGoalSelector(),
                      const SizedBox(width: 8),
                    ],
                    _buildYearSelector(),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(32.0),
                child: OfflinePlaceholderCard(
                  title: AppLocalizations.of(context)!.offlinePlaceholderTitle,
                  message: _error!,
                  onRetry: _loadCalendarData,
                  retryLabel: AppLocalizations.of(context)!.commonRetry,
                ),
              )
            else if (widget.isLoading && widget.practiceDaily == null)
              _PulsingOpacity(child: _buildCalendar())
            else
              _buildCalendar(),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyGoalSelector() {
    final dailyGoalOptions = List<int>.generate(12, (index) => 5 + (index * 5));
    if (!dailyGoalOptions.contains(widget.dailyGoal)) {
      dailyGoalOptions.add(widget.dailyGoal);
      dailyGoalOptions.sort();
    }

    return DropdownButton<int>(
      value: widget.dailyGoal,
      items: dailyGoalOptions.map((goal) {
        return DropdownMenuItem<int>(
          value: goal,
          child: Text(AppLocalizations.of(context)!
              .commonMinutesShort(goal.toString())),
        );
      }).toList(),
      onChanged: (int? newGoal) {
        if (newGoal != null) {
          _onDailyGoalChanged(newGoal);
        }
      },
      style: Theme.of(context).textTheme.bodySmall,
      underline: Container(),
      isDense: true,
    );
  }

  Future<void> _onDailyGoalChanged(int newGoal) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.updateDailyGoal(newGoal);

    if (result['success'] == true) {
      // Calendar will automatically update via didUpdateWidget when dailyGoal changes
      // But we need to reload the calendar data to reflect the new scaling
      _loadCalendarData();
    } else {
      // Show error if update failed
      if (mounted) {
        AppSnackbar.showError(context,
            result['message'] as String? ?? 'Failed to update daily goal');
      }
    }
  }

  Widget _buildYearSelector() {
    final currentYear = DateTime.now().year;

    // Determine start year from user creation date
    int startYear = currentYear - 4; // Default: last 5 years
    if (widget.userCreatedAt != null && widget.userCreatedAt!.isNotEmpty) {
      try {
        final createdAt = DateTime.parse(widget.userCreatedAt!);
        startYear = createdAt.year;
      } catch (_) {
        // If parsing fails, use default
      }
    }

    // Generate list of years from start year to current year
    final years = <int>[];
    for (int year = startYear; year <= currentYear; year++) {
      years.add(year);
    }

    // Ensure selected year is within valid range, adjust if needed
    if (!years.contains(_selectedYear)) {
      _selectedYear = currentYear >= startYear ? currentYear : startYear;
    }

    return DropdownButton<int>(
      value: _selectedYear,
      items: years.map((year) {
        return DropdownMenuItem<int>(
          value: year,
          child: Text(year.toString()),
        );
      }).toList(),
      onChanged: (int? newYear) {
        if (newYear != null) {
          _onYearChanged(newYear);
        }
      },
      style: Theme.of(context).textTheme.bodySmall,
      underline: Container(),
      isDense: true,
    );
  }

  Widget _buildCalendar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;

        // Determine months per row based on screen width
        int monthsPerRow;
        if (screenWidth < 400) {
          // Small screens (app): 3 months per row
          monthsPerRow = 3;
        } else if (screenWidth < 550) {
          // Medium screens (tablet): 4 months per row
          monthsPerRow = 4;
        } else if (screenWidth < 700) {
          // Medium screens: 6 months per row
          monthsPerRow = 6;
        } else {
          // Large screens (1024px and above): 12 months per row
          monthsPerRow = 6;
        }

        // Apply maxMonthsPerRow limit if specified
        if (widget.maxMonthsPerRow != null &&
            monthsPerRow > widget.maxMonthsPerRow!) {
          monthsPerRow = widget.maxMonthsPerRow!;
        }

        // Generate 12 months, arranged in rows
        final months = List.generate(12, (index) => index + 1);
        final rows = <Widget>[];
        final numRows = (12 / monthsPerRow).ceil();

        for (int row = 0; row < numRows; row++) {
          final startIndex = row * monthsPerRow;
          final endIndex =
              (startIndex + monthsPerRow < 12) ? startIndex + monthsPerRow : 12;
          final rowMonths = months.sublist(startIndex, endIndex);
          rows.add(_buildMonthRow(rowMonths));
          if (row < numRows - 1) {
            rows.add(const SizedBox(height: 6));
          }
        }

        return Column(
          children: rows,
        );
      },
    );
  }

  Widget _buildMonthRow(List<int> months) {
    final monthWidgets = <Widget>[];
    for (int i = 0; i < months.length; i++) {
      if (i > 0) {
        monthWidgets.add(const SizedBox(width: 8));
      }
      monthWidgets.add(
        Expanded(
          child: _buildMonth(_selectedYear, months[i]),
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: monthWidgets,
    );
  }

  Widget _buildMonth(int year, int month) {
    final firstDay = DateTime(year, month, 1);
    final lastDay = DateTime(year, month + 1, 0);
    final firstDayOfWeek = firstDay.weekday; // 1 = Monday, 7 = Sunday
    final daysInMonth = lastDay.day;

    final dayWidgets = <Widget>[];

    // Add month header (full month name in title case, app locale)
    final locale = Localizations.localeOf(context);
    final localeString =
        locale.countryCode != null && locale.countryCode!.isNotEmpty
            ? '${locale.languageCode}_${locale.countryCode}'
            : locale.languageCode;
    final monthStr = DateFormat('MMMM', localeString).format(firstDay);
    final monthTitleCase = monthStr.isNotEmpty
        ? '${monthStr[0].toUpperCase()}${monthStr.substring(1).toLowerCase()}'
        : monthStr;
    dayWidgets.add(
      Padding(
        padding: const EdgeInsets.only(bottom: 6.0),
        child: Text(
          monthTitleCase,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
          textAlign: TextAlign.center,
        ),
      ),
    );

    // Weekday initials Monday to Sunday in the app's language (1 Jan 2024 was a Monday).
    final narrowDay = DateFormat('EEEEE', localeString);
    final weekdayLabels = [
      for (var i = 0; i < 7; i++) narrowDay.format(DateTime(2024, 1, 1 + i)),
    ];
    dayWidgets.add(
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: weekdayLabels.map((label) {
          return Expanded(
            child: Center(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: AppTypography.scaleFontSize(8),
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.5),
                    ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    dayWidgets.add(const SizedBox(height: 4));

    // Build grid of days (7 columns, multiple rows)
    final weekRows = <Widget>[];
    final currentWeek = <Widget>[];

    // Add empty cells for days before the first day of the month
    for (int i = 0; i < firstDayOfWeek - 1; i++) {
      currentWeek.add(_buildEmptyDay());
    }

    // Add days of the month
    for (int day = 1; day <= daysInMonth; day++) {
      final date = DateTime(year, month, day);
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final minutes = _dailyMinutes[dateStr] ?? 0;
      final isFuture = _isFutureDate(date);

      currentWeek.add(_buildDay(day, minutes, isFuture, date));

      // Start new row every 7 days
      if (currentWeek.length == 7) {
        weekRows.add(
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.from(currentWeek), // Create a copy of the list
          ),
        );
        currentWeek.clear();
      }
    }

    // Fill remaining cells to complete the last week
    final remainingCells = 7 - currentWeek.length;
    for (int i = 0; i < remainingCells; i++) {
      currentWeek.add(_buildEmptyDay());
    }
    if (currentWeek.isNotEmpty) {
      weekRows.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.from(currentWeek), // Create a copy of the list
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...dayWidgets,
        ...weekRows,
      ],
    );
  }

  Widget _buildDay(int dayNumber, int minutes, bool isFuture, DateTime date) {
    final color = isFuture
        ? Colors.transparent
        : _getColorForDay(context, minutes, isFuture);
    final opacity = isFuture ? 0.3 : 1.0;
    final isInteractive = !isFuture && minutes > 0;
    final dayKey = ValueKey<String>(
      'exercise-calendar-day-${DateFormat('yyyy-MM-dd').format(date)}',
    );

    // Keep one consistent white text color across all day cells.
    Color textColor;
    if (isFuture) {
      textColor = Colors.white.withValues(alpha: 0.45 * opacity);
    } else if (minutes > 0) {
      textColor = Colors.white.withValues(alpha: 0.9);
    } else {
      textColor = Colors.white.withValues(alpha: 0.65 * opacity);
    }

    return Expanded(
      child: GestureDetector(
        key: dayKey,
        onTapDown: isInteractive
            ? (details) => _showDayLearningTime(date, minutes, details)
            : null,
        child: Container(
          margin: const EdgeInsets.all(0.5),
          height: 14,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(
              color: isFuture
                  ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.2)
                  : Theme.of(context)
                      .colorScheme
                      .outline
                      .withValues(alpha: 0.1),
              width: 0.5,
            ),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Center(
            child: Text(
              dayNumber.toString(),
              style: TextStyle(
                fontSize: AppTypography.scaleFontSize(7),
                color: textColor,
                fontWeight: minutes > 0 ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyDay() {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.all(0.5),
        height: 14,
      ),
    );
  }
}

/// Fades the empty grid in and out while the days load; one ticker for all cells.
class _PulsingOpacity extends StatefulWidget {
  const _PulsingOpacity({required this.child});

  final Widget child;

  @override
  State<_PulsingOpacity> createState() => _PulsingOpacityState();
}

class _PulsingOpacityState extends State<_PulsingOpacity>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  late final Animation<double> _opacity = Tween<double>(begin: 0.35, end: 0.8)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: IgnorePointer(child: widget.child),
    );
  }
}
