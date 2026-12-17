import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

int configuredReviewIntervalHoursForBin(
  int binNumber,
  LeitnerDistribution? distribution,
) =>
    (distribution?.settings ?? const LeitnerSettings())
        .reviewIntervalHoursForBin(binNumber);

String formatLeitnerInterval(BuildContext context, int hours) {
  final l10n = AppLocalizations.of(context)!;
  final parts = <String>[];
  final totalMonths = hours ~/ 672;
  final remainingAfterMonths = hours % 672;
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
