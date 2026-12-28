import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/kind_move_confirm_dialog.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/data/kind_move_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _service = KindMoveService();

/// Asks the API what moving the deck [id] (else the card) to [kind] would do, and the user
/// whether to do it. False: they said no, or the move was refused and they were told why.
Future<bool> confirmKindMove(BuildContext context, int id, CardKind kind, {required bool isDeck}) async {
  try {
    final move = isDeck ? _service.moveDeck : _service.moveCard;
    final plan = await move(id, kind, dryRun: true);
    if (!context.mounted) return false;
    return await showKindMoveConfirmDialog(context, plan, isDeck: isDeck);
  } catch (error) {
    if (context.mounted) _showFailure(context, error);
    return false;
  }
}

/// Moves [deck] to [kind] and reloads what shows its cards. False: it failed (and was said).
Future<bool> moveDeckToKind(BuildContext context, Topic deck, CardKind kind) {
  final store = context.read<CardProcessingStore>();
  // The cards still being made for this deck: their rows would stay in the list they leave.
  final pending = [
    for (final id in store.pendingConceptIdsOf(deck.kind))
      if (store.chromeFor(id)?.topics.any((topic) => topic['id'] == deck.id) ?? false) id,
  ];
  return _move(context, () => _service.moveDeck(deck.id, kind, dryRun: false), pending);
}

/// Moves the card to [kind] and reloads what shows it. False: it failed (and was said).
Future<bool> moveCardToKind(BuildContext context, int conceptId, CardKind kind) =>
    _move(context, () => _service.moveCard(conceptId, kind, dryRun: false), [conceptId]);

Future<bool> _move(BuildContext context, Future<void> Function() move, List<int> conceptIds) async {
  final bridge = context.read<PendingCardsRefreshBridge>();
  final userCards = context.read<UserCardsDataRefreshNotifier>();
  final userId = context.read<AuthProvider>().currentUser?.id;
  try {
    await move();
  } catch (error) {
    if (context.mounted) _showFailure(context, error);
    return false;
  }
  userCards.request(userId: userId); // the Learn screens and the deck counts
  await bridge.notifyCardsMoved(conceptIds); // the Cards lists of both subjects
  return true;
}

/// A refusal says why in the API's own words; anything else gets the app's.
void _showFailure(BuildContext context, Object error) {
  final refused = error is HttpException && error is! ServerException && error is! RateLimitException;
  AppSnackbar.showError(context, refused ? error.message : AppLocalizations.of(context)!.kindMoveFailed);
}
