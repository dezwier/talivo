import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/kind_move_coordinator.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';

/// Saves the card editor. A card put in the other subject is moved first, once the user
/// confirmed what that does: the API refuses a deck of a kind the card does not have yet.
/// False: nothing was saved, or only the move.
Future<bool> saveConceptWithKindMove(BuildContext context, EditConceptController controller) async {
  final kind = controller.kindToMoveTo;
  // Without a term nothing is saved; updateConcept says so.
  if (kind != null && controller.termController.text.trim().isNotEmpty) {
    final conceptId = controller.item.conceptId;
    if (!await confirmKindMove(context, conceptId, kind, isDeck: false)) return false;
    if (!context.mounted || !await moveCardToKind(context, conceptId, kind)) return false;
    controller.markMoved();
  }
  return controller.updateConcept();
}

/// The move reloads the Cards lists before the card is saved: this loads them again, once the
/// save and the background generation are done. Null when the card was not moved.
Future<void> Function()? listReloadAfterMove(BuildContext context, EditConceptController controller) {
  if (!controller.moved) return null;
  final bridge = context.read<PendingCardsRefreshBridge>();
  return () => bridge.notifyCardsMoved(const []); // forgets nothing: the card may be generating
}
