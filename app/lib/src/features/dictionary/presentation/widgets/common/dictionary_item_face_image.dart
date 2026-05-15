part of 'dictionary_item.dart';

/// Card-image rendering: dummy logged-out artwork, the collector image stack
/// with bottom fade gradient, and the optional action overlay (delegated to
/// [_DictionaryItemFaceActions._buildImageActionOverlay]).
extension _DictionaryItemFaceImage on _DictionaryItemWidgetState {
  Widget _buildDummyCardImage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        dictionaryLoggedOutDummyImageAsset,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    );
  }

  Widget _buildCollectorImage(BuildContext context) {
    final imageStack = ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: widget.item.conceptId == 0
                ? _buildDummyCardImage(context)
                : ConceptImageWidget(
                    item: widget.item,
                    onItemUpdated: (updatedItem) {
                      widget.onItemUpdated?.call(updatedItem);
                    },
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
              motionRadians: _rotationAngle,
              cornerRadius: 16,
              clipShape: SpecularOverlayClip.roundedTopStrip,
            ),
          ),
          if (_showActionOverlay) _buildImageActionOverlay(),
        ],
      ),
    );

    return imageStack;
  }
}
