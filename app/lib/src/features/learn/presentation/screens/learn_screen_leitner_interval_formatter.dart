part of 'learn_screen.dart';

extension _LearnScreenLeitnerIntervalFormatter on _LearnScreenState {
  int _calculateLeitnerIntervalHours(int binNumber, int intervalStartHours) {
    if (binNumber <= 0) return intervalStartHours;
    if (binNumber == 1 || binNumber == 2) return intervalStartHours;
    int fibPrev = intervalStartHours;
    int fibCurr = intervalStartHours;
    for (int i = 3; i <= binNumber; i++) {
      final fibNext = fibPrev + fibCurr;
      fibPrev = fibCurr;
      fibCurr = fibNext;
    }
    return fibCurr;
  }

  String _formatIntervalForBin(BuildContext context, int hours) {
    final l10n = AppLocalizations.of(context)!;
    final parts = <String>[];
    final totalMonths = hours ~/ 720;
    final remainingAfterMonths = hours % 720;
    final totalWeeks = remainingAfterMonths ~/ 168;
    final remainingAfterWeeks = remainingAfterMonths % 168;
    final totalDays = remainingAfterWeeks ~/ 24;
    final remainingHours = remainingAfterWeeks % 24;
    if (totalMonths > 0) {
      parts.add(
        '$totalMonths ${totalMonths == 1 ? l10n.aboutTimeUnitMonth : l10n.aboutTimeUnitMonths}',
      );
      if (parts.length < 2 && totalWeeks > 0) {
        parts.add(
          '$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}',
        );
      } else if (parts.length < 2 && totalDays > 0) {
        parts.add(
          '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}',
        );
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add(
          '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}',
        );
      }
    } else if (totalWeeks > 0) {
      parts.add(
        '$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}',
      );
      if (parts.length < 2 && totalDays > 0) {
        parts.add(
          '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}',
        );
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add(
          '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}',
        );
      }
    } else if (totalDays > 0) {
      parts.add(
        '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}',
      );
      if (parts.length < 2 && remainingHours > 0) {
        parts.add(
          '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}',
        );
      }
    } else {
      parts.add(
        '$hours ${hours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}',
      );
    }
    return parts.take(2).join(' ');
  }
}
