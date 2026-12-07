import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/common_widgets/card_face_specular_overlay.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// Talivo's look for lfd_ui's [TurnableCard], aligned with dictionary cards:
/// the surface colour with the dictionary card shadow.
BoxDecoration Function(BuildContext, double) talivoTurnableCardDecoration(
  double borderRadius,
) {
  return (context, angle) => BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: dictionaryCardBoxShadow(flipAngleRadians: angle),
      );
}

/// The specular strip over the top (square image) band of each face of a
/// [TurnableCard]; it moves with the turn.
Widget Function(BuildContext, double) talivoTurnableCardFaceOverlay(
  double borderRadius,
) {
  return (context, rotation) => LayoutBuilder(
        builder: (context, constraints) {
          final h = specularTopSquareImageBandHeight(constraints);
          if (h <= 0 || constraints.maxWidth <= 0) {
            return const SizedBox.shrink();
          }
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: constraints.maxWidth,
              height: h,
              child: CardFaceSpecularOverlay(
                motionRadians: rotation,
                cornerRadius: borderRadius,
                clipShape: SpecularOverlayClip.roundedTopStrip,
              ),
            ),
          );
        },
      );
}
