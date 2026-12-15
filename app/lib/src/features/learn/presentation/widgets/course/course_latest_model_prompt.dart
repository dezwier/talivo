import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/data/latest_course_model_store.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/domain/latest_course_model.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Moves the user's course to the newest model. Defaults to
/// [GrammarCatalogService.onboardCatalog] without a model ("latest").
typedef LatestCourseModelOnboarder = Future<void> Function();

bool _promptOpen = false;

/// Asks whether to onboard "latest". The real model name is never shown.
Future<bool> showLatestCourseModelDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey<String>('course-latest-model-dialog'),
      title: Text(l10n.courseLatestModelTitle),
      content: Text(l10n.courseLatestModelBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.courseLatestModelNotNow),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.courseLatestModelOnboard),
        ),
      ],
    ),
  );
  return accepted == true;
}

/// Onboards "latest" and says how it went. Returns whether it worked.
Future<bool> onboardLatestCourseModel(
  BuildContext context, {
  LatestCourseModelOnboarder? onboard,
}) async {
  final l10n = AppLocalizations.of(context)!;
  try {
    await (onboard ?? () => GrammarCatalogService.onboardCatalog())();
  } catch (_) {
    if (context.mounted) {
      AppSnackbar.showError(context, l10n.courseLatestModelFailed);
    }
    return false;
  }
  if (context.mounted) {
    AppSnackbar.showSuccess(context, l10n.courseLatestModelDone);
  }
  return true;
}

/// Course tab: when the user is not on the newest model, asks once per new
/// model to onboard "latest". On "not now" it remembers that model and points
/// to Settings, where the option stays until the user takes it.
Future<void> maybeOfferLatestCourseModel(
  BuildContext context, {
  required GrammarCatalogList catalog,
  required int? userId,
  required String learningLanguageCode,
  required String nativeLanguageCode,
  LatestCourseModelStore store = const LatestCourseModelStore(),
  LatestCourseModelOnboarder? onboard,
}) async {
  final latest = catalog.latestCatalogModel?.trim() ?? '';
  if (userId == null || _promptOpen) return;
  if (!shouldOfferLatestCourseModel(catalog)) return;
  _promptOpen = true;
  try {
    final declined = await store.declined(
      userId: userId,
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
    );
    if (!shouldOfferLatestCourseModel(catalog, declinedLatest: declined)) {
      return;
    }
    if (!context.mounted) return;
    final accepted = await showLatestCourseModelDialog(context);
    if (!context.mounted) return;
    if (accepted) {
      await onboardLatestCourseModel(context, onboard: onboard);
      return;
    }
    await store.saveDeclined(
      userId: userId,
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
      latestModel: latest,
    );
    if (context.mounted) {
      AppSnackbar.showNeutral(
        context,
        AppLocalizations.of(context)!.courseLatestModelLater,
      );
    }
  } finally {
    _promptOpen = false;
  }
}
