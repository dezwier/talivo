import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/card_photo_glow.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';

/// Card-image stack: dummy logged-out artwork or collector image, its foot
/// fading out onto the card's glow. The card's shine comes from lfd_ui's CardSlab.
class DictionaryItemCollectorImage extends StatelessWidget {
  final DictionaryConceptChrome chrome;
  final Widget? actionOverlay;
  final void Function(PairedDictionaryItem updatedItem)? onItemUpdated;

  const DictionaryItemCollectorImage({
    super.key,
    required this.chrome,
    this.actionOverlay,
    this.onItemUpdated,
  });

  /// Opaque down to the last [CardPhotoGlow.photoFadePortion], then out along
  /// a smoothstep (as the printed cards bake it).
  static Shader _photoFade(Rect bounds) {
    const portion = CardPhotoGlow.photoFadePortion;
    const steps = 8;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.black,
        for (var i = 0; i <= steps; i++)
          Colors.black.withValues(alpha: 1 - _smooth(i / steps)),
      ],
      stops: [
        0,
        for (var i = 0; i <= steps; i++) 1 - portion + portion * i / steps,
      ],
    ).createShader(bounds);
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            // The photo's foot fades out onto the card's glow
            // (DictionaryItemCardGlow, behind the face).
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: _photoFade,
              child: chrome.conceptId == 0
                  ? Image.asset(
                      dictionaryLoggedOutDummyImageAsset,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                    )
                  : ConceptImageWidget(
                      key: ValueKey<int>(chrome.conceptId),
                      chrome: chrome,
                      onItemUpdated: onItemUpdated == null
                          ? null
                          : (updated) => onItemUpdated!(updated),
                      showEditButtons: false,
                      onEditButtonsChanged: () {},
                      edgeToEdge: true,
                    ),
            ),
          ),
          if (actionOverlay != null) actionOverlay!,
        ],
      ),
    );
  }
}
