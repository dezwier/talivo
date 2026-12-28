import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/kind_move_coordinator.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';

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
