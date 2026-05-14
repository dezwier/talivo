import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Checks whether the learn action should be blocked with a user-visible message.
Future<String?> learnBlockedMessageForNewCard({
  required BuildContext context,
  required User user,
  required String learningLanguageCode,
  required int conceptId,
}) async {
  final learningCode = learningLanguageCode.trim().toLowerCase();
  if (learningCode.isEmpty) return null;

  final result = await LearnService.getNewCards(
    userId: user.id,
    language: learningCode,
    nativeLanguage: user.langNative,
    maxN: 1,
    includeWithUserLemma: false,
    includeWithoutUserLemma: true,
    cardMode: 'new',
    conceptId: conceptId,
    learningScriptCodes: null,
  );
  if (!context.mounted) return null;

  if (result['success'] != true) {
    return result['message'] as String? ?? 'Could not check learning status';
  }

  final concepts = result['concepts'] as List<dynamic>? ?? const [];
  if (concepts.isNotEmpty) {
    return null;
  }

  var hasMultipleScripts = false;
  try {
    final scripts = await LearnService.getLanguageScripts(
      languageCode: learningCode,
    );
    hasMultipleScripts = scripts.length >= 2;
  } catch (_) {}
  return hasMultipleScripts
      ? 'You are already learning this card (all scripts).'
      : 'You are already learning this card.';
}

/// Generates a missing lemma for [languageCode] and refreshes the concept in the caller's store.
Future<void> generateMissingLemmaForLanguage(
  BuildContext context, {
  required int conceptId,
  required String languageCode,
  required Future<void> Function(int conceptId) refreshConcept,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final isOnline =
      Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
  if (!isOnline) {
    AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
    return;
  }
  final normalizedLanguageCode = languageCode.trim().toLowerCase();
  if (normalizedLanguageCode.isEmpty) return;
  final quotaResult = await ConceptService.getDailyQuota();
  final remaining =
      (quotaResult['success'] == true && quotaResult['data'] != null)
          ? (quotaResult['data'] as Map<String, dynamic>)['remaining_today']
              as int?
          : null;
  if (remaining != null && remaining <= 0) {
    if (context.mounted) {
      AppSnackbar.showError(context, l10n.lemmaRegenerateQuotaExceeded);
    }
    return;
  }
  final result = await FlashcardService.generateCardsForConcept(
    conceptId: conceptId,
    languages: [normalizedLanguageCode],
  );
  if (!context.mounted) return;
  if (result['success'] != true) {
    AppSnackbar.showError(
      context,
      l10n.lemmaRegenerateError(
        result['message'] as String? ?? 'Unknown error',
      ),
    );
    return;
  }
  await refreshConcept(conceptId);
}
