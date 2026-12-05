import 'package:flutter/material.dart';
import 'package:lfd_moderation/lfd_moderation.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart' show AppSnackbar;
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/content_report_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The shared report sheet's texts in the app language.
ReportStrings reportStrings(AppLocalizations l10n, {required String title}) {
  return ReportStrings(
    title: title,
    reason: l10n.reportReasonLabel,
    details: l10n.reportDetailsLabel,
    addScreenshot: l10n.reportAddScreenshot,
    removeScreenshot: l10n.reportRemoveScreenshot,
    submit: l10n.reportSubmit,
    submitting: l10n.reportSubmitting,
    sent: l10n.reportSentSuccess,
    failed: l10n.reportErrorGeneric,
    loadFailed: l10n.reportLoadError,
    retry: l10n.reportRetry,
    pendingTitle: l10n.reportPendingIntroTitle,
    pendingBody: l10n.reportPendingIntroBody,
    pendingDetails: l10n.reportDetailsSectionTitle,
    submittedAt: l10n.reportSubmittedAtLabel,
    status: l10n.reportStatusLabel,
    notes: l10n.reportViewNotesLabel,
    screenshot: l10n.reportScreenshotLabel,
    screenshotFailed: l10n.reportScreenshotLoadFailed,
    resolved: l10n.reportOutcomeResolved,
    dismissed: l10n.reportOutcomeDismissed,
    reasons: {
      'spam': l10n.reportReasonSpam,
      'harassment_or_abuse': l10n.reportReasonHarassment,
      'incorrect_or_misleading': l10n.reportReasonIncorrect,
      'copyright_or_ip': l10n.reportReasonCopyright,
      'duplicate_or_low_quality': l10n.reportReasonDuplicate,
      'other': l10n.reportReasonOther,
    },
    statuses: {
      ...const ReportStrings().statuses,
      'new': l10n.reportStatusValueNew,
      'in_review': l10n.reportStatusValueInReview,
    },
  );
}

/// Opens the shared report sheet with the app's API, texts and snackbars.
Future<ReportResult?> showAppReportSheet(
  BuildContext context, {
  required String targetType,
  required int targetId,
  required ReportStrings strings,
  String? subtitle,
  Map<String, String> extra = const {},
  bool allowScreenshot = true,
  String? option,
  String? optionHint,
}) {
  return showReportSheet(
    context,
    api: ContentReportService.api,
    targetType: targetType,
    targetId: targetId,
    strings: strings,
    subtitle: subtitle,
    extra: extra,
    allowScreenshot: allowScreenshot,
    option: option,
    optionHint: optionHint,
    describeError: (e) =>
        e is ApiException && e.message.isNotEmpty ? e.message : strings.failed,
    onMessage: (message, isError) {
      if (!context.mounted) return;
      if (isError) {
        AppSnackbar.showError(context, message);
      } else {
        AppSnackbar.showSuccess(context, message);
      }
    },
  );
}

/// Opens the report sheet for a dictionary [item] (a card).
Future<void> showReportContentDrawer(
  BuildContext context, {
  required PairedDictionaryItem item,
}) async {
  final l10n = AppLocalizations.of(context)!;
  if (item.conceptId <= 0) {
    AppSnackbar.showError(context, l10n.reportErrorGeneric);
    return;
  }
  final src = item.sourceCard;
  final tgt = item.targetCard;
  await showAppReportSheet(
    context,
    targetType: 'card',
    targetId: item.conceptId,
    strings: reportStrings(l10n, title: l10n.reportContentTitle),
    extra: {
      if (src != null && src.id > 0) 'lemma_source_id': '${src.id}',
      if (tgt != null && tgt.id > 0) 'lemma_target_id': '${tgt.id}',
    },
  );
}
