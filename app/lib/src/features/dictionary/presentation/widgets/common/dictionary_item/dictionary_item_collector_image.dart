import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/card_face_specular_overlay.dart';
import 'package:archipelago/src/common_widgets/concept_image_bottom_fade_overlay.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';

/// Card-image stack: dummy logged-out artwork or collector image with fade + specular.
class DictionaryItemCollectorImage extends StatelessWidget {
  final DictionaryConceptChrome chrome;
  final double motionRadians;
  final Widget? actionOverlay;
  final void Function(PairedDictionaryItem updatedItem)? onItemUpdated;

  const DictionaryItemCollectorImage({
    super.key,
    required this.chrome,
    required this.motionRadians,
    this.actionOverlay,
    this.onItemUpdated,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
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
          const Positioned.fill(
            child: ConceptImageBottomFadeOverlay(),
          ),
          Positioned.fill(
            child: CardFaceSpecularOverlay(
              motionRadians: motionRadians,
              cornerRadius: 16,
              clipShape: SpecularOverlayClip.roundedTopStrip,
            ),
          ),
          if (actionOverlay != null) actionOverlay!,
        ],
      ),
    );
  }
}
