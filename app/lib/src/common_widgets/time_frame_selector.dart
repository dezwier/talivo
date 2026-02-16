import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Time frame options for leaderboard filtering
enum TimeFrame {
  week,
  month,
  allTime,
}

extension TimeFrameExtension on TimeFrame {
  String get displayName {
    switch (this) {
      case TimeFrame.week:
        return 'This Week';
      case TimeFrame.month:
        return 'This Month';
      case TimeFrame.allTime:
        return 'All Time';
    }
  }

  String get apiValue {
    switch (this) {
      case TimeFrame.week:
        return 'week';
      case TimeFrame.month:
        return 'month';
      case TimeFrame.allTime:
        return 'all_time';
    }
  }

  static TimeFrame fromApiValue(String value) {
    switch (value) {
      case 'week':
        return TimeFrame.week;
      case 'month':
        return TimeFrame.month;
      case 'all_time':
        return TimeFrame.allTime;
      default:
        return TimeFrame.allTime;
    }
  }
}

/// Compact time frame selector widget
/// Uses a dropdown menu for space efficiency
class TimeFrameSelector extends StatelessWidget {
  final TimeFrame selectedTimeFrame;
  final ValueChanged<TimeFrame> onTimeFrameChanged;

  const TimeFrameSelector({
    super.key,
    required this.selectedTimeFrame,
    required this.onTimeFrameChanged,
  });

  static String _displayName(BuildContext context, TimeFrame frame) {
    final l10n = AppLocalizations.of(context)!;
    switch (frame) {
      case TimeFrame.week:
        return l10n.leaderboardTimeFrameThisWeek;
      case TimeFrame.month:
        return l10n.leaderboardTimeFrameThisMonth;
      case TimeFrame.allTime:
        return l10n.leaderboardTimeFrameAllTime;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<TimeFrame>(
      initialValue: selectedTimeFrame,
      onSelected: onTimeFrameChanged,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today,
              size: 16,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 8),
            Text(
              _displayName(context, selectedTimeFrame),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 16,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
      itemBuilder: (BuildContext context) => [
        PopupMenuItem<TimeFrame>(
          value: TimeFrame.week,
          child: Row(
            children: [
              Icon(
                selectedTimeFrame == TimeFrame.week
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(_displayName(context, TimeFrame.week)),
            ],
          ),
        ),
        PopupMenuItem<TimeFrame>(
          value: TimeFrame.month,
          child: Row(
            children: [
              Icon(
                selectedTimeFrame == TimeFrame.month
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(_displayName(context, TimeFrame.month)),
            ],
          ),
        ),
        PopupMenuItem<TimeFrame>(
          value: TimeFrame.allTime,
          child: Row(
            children: [
              Icon(
                selectedTimeFrame == TimeFrame.allTime
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(_displayName(context, TimeFrame.allTime)),
            ],
          ),
        ),
      ],
    );
  }
}
