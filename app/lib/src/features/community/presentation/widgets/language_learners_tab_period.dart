import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';

/// Earliest period: 1 December 2025. No "Previous" when that would go before this.
bool languageLearnersIsBeforeEarliestPeriod(DateTime start) =>
    start.year < 2025 || (start.year == 2025 && start.month < 12);

/// Minimum (most negative) period offset that still has period start >= 1 Dec 2025.
int languageLearnersMinPeriodOffset(TimeFrame timeFrame, DateTime nowUtc) {
  switch (timeFrame) {
    case TimeFrame.week:
      final daysSinceMonday = nowUtc.weekday - 1;
      final thisMonday = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day)
          .subtract(Duration(days: daysSinceMonday));
      final daysToEarliest =
          DateTime.utc(2025, 12, 1).difference(thisMonday).inDays;
      return (daysToEarliest / 7).ceil();
    case TimeFrame.month:
      final monthsFromNow =
          (nowUtc.year - 2025) * 12 + (nowUtc.month - 12);
      return monthsFromNow <= 0 ? 0 : -monthsFromNow;
    case TimeFrame.year:
      return 2025 - nowUtc.year;
  }
}

/// Returns period start (and end for closed periods) in UTC for display.
/// Matches backend get_time_frame_range logic (Monday-based week).
(DateTime start, DateTime? end) languageLearnersPeriodRangeForOffset(
  TimeFrame timeFrame,
  int periodOffset,
  DateTime nowUtc,
) {
  if (periodOffset > 0) return (nowUtc, null);
  switch (timeFrame) {
    case TimeFrame.week:
      final daysSinceMonday = nowUtc.weekday - 1;
      final thisMonday = DateTime.utc(
        nowUtc.year,
        nowUtc.month,
        nowUtc.day,
      ).subtract(Duration(days: daysSinceMonday));
      if (periodOffset == 0) return (thisMonday, nowUtc);
      final start = thisMonday.add(Duration(days: periodOffset * 7));
      final end = thisMonday.add(Duration(days: (periodOffset + 1) * 7));
      return (start, end);
    case TimeFrame.month:
      final firstThisMonth = DateTime.utc(nowUtc.year, nowUtc.month, 1);
      if (periodOffset == 0) return (firstThisMonth, nowUtc);
      int year = nowUtc.year, month = nowUtc.month;
      for (var i = 0; i < periodOffset.abs(); i++) {
        month--;
        if (month < 1) {
          month += 12;
          year--;
        }
      }
      final start = DateTime.utc(year, month, 1);
      var endMonth = month + 1, endYear = year;
      if (endMonth > 12) {
        endMonth = 1;
        endYear++;
      }
      return (start, DateTime.utc(endYear, endMonth, 1));
    case TimeFrame.year:
      final firstThisYear = DateTime.utc(nowUtc.year, 1, 1);
      if (periodOffset == 0) return (firstThisYear, nowUtc);
      final y = nowUtc.year + periodOffset;
      return (DateTime.utc(y, 1, 1), DateTime.utc(y + 1, 1, 1));
  }
}

/// Period label for center: "16/02–22/02" (week), "January" (month), "2026" (year).
String languageLearnersPeriodLabel(
  TimeFrame timeFrame,
  int effectivePeriodOffset,
  BuildContext context,
) {
  final nowUtc = DateTime.now().toUtc();
  final (start, _) =
      languageLearnersPeriodRangeForOffset(timeFrame, effectivePeriodOffset, nowUtc);
  final locale = Localizations.localeOf(context);
  final localeString = locale.countryCode != null && locale.countryCode!.isNotEmpty
      ? '${locale.languageCode}_${locale.countryCode}'
      : locale.languageCode;
  switch (timeFrame) {
    case TimeFrame.week:
      final fmt = DateFormat('dd/MM', localeString);
      final sunday = start.add(const Duration(days: 6));
      return '${fmt.format(start)}–${fmt.format(sunday)}';
    case TimeFrame.month:
      return DateFormat('MMMM', localeString).format(start);
    case TimeFrame.year:
      return DateFormat('y').format(start);
  }
}

/// True if "Previous" should be disabled. Week/month: before 1 Dec 2025. Year: before year 2025.
bool languageLearnersCannotGoEarlier(
  TimeFrame timeFrame,
  int periodOffset,
  DateTime nowUtc,
) {
  final (currentStart, _) =
      languageLearnersPeriodRangeForOffset(timeFrame, periodOffset, nowUtc);
  final (previousStart, _) =
      languageLearnersPeriodRangeForOffset(timeFrame, periodOffset - 1, nowUtc);
  switch (timeFrame) {
    case TimeFrame.year:
      return currentStart.year < 2025 || previousStart.year < 2025;
    case TimeFrame.week:
    case TimeFrame.month:
      return languageLearnersIsBeforeEarliestPeriod(currentStart) ||
          languageLearnersIsBeforeEarliestPeriod(previousStart);
  }
}
