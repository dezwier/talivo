import 'dart:async';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Opens the edit drawer for [item] and, when saved, shows the close message, runs [refresh],
/// and regenerates changed lemmas in the background ([refresh] again when that finishes).
///
/// [beforeRefresh] runs after the snackbar, before the first refresh. [notifyUserId] also
/// refreshes that user's notifications when the background generation ends.
Future<void> editConceptWithFeedback(
  BuildContext context,
  PairedDictionaryItem item, {
  required Future<void> Function(PairedDictionaryItem item) onDelete,
  required Future<void> Function() refresh,
  VoidCallback? onEditDoneWithoutRegen,
  VoidCallback? beforeRefresh,
  bool recordInPlaceActivity = false,
  int? notifyUserId,
}) async {
  final userCards = context.read<UserCardsDataRefreshNotifier?>();
  final result = await showEditConceptDrawer(context, item, onDelete: onDelete);
  if (result?.success != true) return;
  // Before the mounted check: the lists are not this screen's.
  unawaited(result!.reloadLists?.call());
  userCards?.request(userId: item.userId); // the Learn screens: their lessons have the old card
  if (!context.mounted) return;
  final saved = result;
  onEditDoneWithoutRegen?.call();
  AppSnackbar.showSuccess(
    context,
    saved.closeMessage.isNotEmpty ? saved.closeMessage : 'Changes saved.',
    duration: const Duration(seconds: 4),
  );
  // Always refresh the row so concept-level fields (description, attribution, term,
  // topics, photo date) match the server — not only when lemmas regenerate.
  beforeRefresh?.call();
  final processingStore = Provider.of<CardProcessingStore>(
    context,
    listen: false,
  );
  if (recordInPlaceActivity) {
    processingStore.recordInPlaceActivity(item.conceptId);
  }
  await refresh();
  if (!saved.hadLemmaMutations || !context.mounted) return;
  final notificationStore = notifyUserId == null
      ? null
      : Provider.of<UserNotificationStore>(context, listen: false);
  if (recordInPlaceActivity) {
    processingStore.recordInPlaceActivity(item.conceptId);
  }
  processingStore.addEditInProgress(item.conceptId);
  runEditGenerationInBackground(
    result: saved,
    conceptId: item.conceptId,
  ).catchError((Object _) {
    // "Changes saved" was shown for the card itself; the words are written here, afterwards.
    if (!context.mounted) return;
    AppSnackbar.showError(context, AppLocalizations.of(context)!.accountFailed);
  }).whenComplete(() {
    processingStore.removeEditInProgress(item.conceptId);
    unawaited(saved.reloadLists?.call());
    userCards?.request(userId: item.userId);
    if (!context.mounted) return;
    notificationStore?.refreshInBackground(authenticatedUserId: notifyUserId!);
    refresh();
  });
}

/// Asks to confirm, deletes the concept, syncs local state and runs [onDeleted], then closes
/// the edit and concept drawers (delete starts from edit) and reports the outcome.
Future<void> confirmAndDeleteConcept(
  BuildContext context,
  PairedDictionaryItem item, {
  required int? userId,
  Future<void> Function()? onDeleted,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => const DeleteDictionaryDialog(),
  );
  if (confirmed != true || !context.mounted) return;
  final processingStore = Provider.of<CardProcessingStore>(
    context,
    listen: false,
  );
  final userCards = context.read<UserCardsDataRefreshNotifier?>();
  try {
    await DictionaryService.instance.deleteConcept(conceptId: item.conceptId);
    processingStore.forgetConcept(item.conceptId);
    userCards?.request(userId: item.userId);
    await DictionaryLocalConceptSync.onConceptDeleted(
      conceptId: item.conceptId,
      userId: userId,
    );
    await onDeleted?.call();
    if (!context.mounted) return;
    final navigator = Navigator.of(context);
    await navigator.maybePop();
    if (!context.mounted) return;
    await navigator.maybePop();
    if (!context.mounted) return;
    AppSnackbar.showSuccess(
      context,
      AppLocalizations.of(context)!.topicsTranslationDeletedSuccess,
    );
  } catch (e) {
    if (!context.mounted) return;
    AppSnackbar.showError(
      context,
      '${AppLocalizations.of(context)!.topicsTranslationDeleteFailed}: $e',
    );
  }
}
