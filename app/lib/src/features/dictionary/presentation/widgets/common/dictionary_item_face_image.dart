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
    final fadeColor = Theme.of(context).colorScheme.surface;
    final fadeStops = _DictionaryItemWidgetState._imageBottomFadeStopFactors
        .map((factor) =>
            factor * _DictionaryItemWidgetState._imageBottomFadePortion)
        .toList(growable: false);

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
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      fadeColor,
                      fadeColor.withValues(alpha: 0.96),
                      fadeColor.withValues(alpha: 0.86),
                      fadeColor.withValues(alpha: 0.70),
                      fadeColor.withValues(alpha: 0.50),
                      fadeColor.withValues(alpha: 0.32),
                      fadeColor.withValues(alpha: 0.18),
                      fadeColor.withValues(alpha: 0.08),
                      fadeColor.withValues(alpha: 0.02),
                      fadeColor.withValues(alpha: 0),
                    ],
                    stops: fadeStops,
                  ),
                ),
              ),
            ),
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
