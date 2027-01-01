import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/common_widgets/talivo_turnable_card_look.dart';
import 'package:archipelago/src/core/images/concept_card_image.dart';
import 'package:lfd_ui/lfd_ui.dart';

/// Fallback dictionary-less shell for close / cloze-free: image compresses vertically
/// when the parent supplies a bounded height (e.g. [Expanded] input phase column).
class ClozeFallbackTurnableExerciseCard extends StatelessWidget {
  const ClozeFallbackTurnableExerciseCard({
    super.key,
    required this.imageUrl,
    this.conceptId,
    required this.frontContent,
    required this.backContent,
    this.faceContentPadding = const EdgeInsets.fromLTRB(16, 8, 16, 16),
    this.onPhysicalBackFaceVisibleChanged,
  });

  final String imageUrl;
  final int? conceptId;
  final Widget frontContent;
  final Widget backContent;
  final EdgeInsets faceContentPadding;
  final ValueChanged<bool>? onPhysicalBackFaceVisibleChanged;

  Widget _face(BuildContext context, Widget content) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                final side = math.min(w, h);
                final resolvedConceptId = conceptId ??
                    ConceptCardImage.conceptIdFromImageUrl(imageUrl);
                return Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: w,
                    height: side,
                    child: resolvedConceptId != null && resolvedConceptId > 0
                        ? ConceptCardImage(
                            conceptId: resolvedConceptId,
                            imageUrl: imageUrl,
                          )
                        : Image(
                            image: ResizeImage(
                              CachedConceptImage(imageUrl),
                              width: 1024,
                              height: 1024,
                            ),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: Icon(
                                  Icons.broken_image,
                                  size: 64,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.3),
                                ),
                              );
                            },
                          ),
                  ),
                );
              },
            ),
          ),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: faceContentPadding,
              child: content,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixedH =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
                ? constraints.maxHeight
                : null;
        return TurnableCard(
          borderRadius: 16,
          decoration: talivoTurnableCardDecoration(16),
          outerPadding: const EdgeInsets.only(bottom: 8.0),
          dismissKeyboardOnInteraction: true,
          prelayoutFacesForHeight: fixedH == null,
          fixedFaceHeight: fixedH,
          onBackFaceVisibleChanged: onPhysicalBackFaceVisibleChanged,
          front: _face(context, frontContent),
          back: _face(context, backContent),
        );
      },
    );
  }
}
