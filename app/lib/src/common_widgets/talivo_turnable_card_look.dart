import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// Talivo's look for lfd_ui's [TurnableCard], aligned with dictionary cards:
/// the surface colour with the dictionary card shadow. Its shine comes from
/// the card itself (lfd_ui's CardSlab), so there is no face overlay.
BoxDecoration Function(BuildContext, double) talivoTurnableCardDecoration(
  double borderRadius,
) {
  return (context, angle) => BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: dictionaryCardBoxShadow(flipAngleRadians: angle),
      );
}
