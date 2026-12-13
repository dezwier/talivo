part of 'dictionary_item.dart';

extension _DictionaryItemFace on _DictionaryItemWidgetState {
  static const Color _evaluationSuccessColor = Color(0xFF3B7A57);
  static const Color _evaluationErrorColor = Color(0xFF8C4A4A);
  static const Color _evaluationNeutralColor = Color(0xFF5F6B7A);

  /// Placeholder until [ _asymComputedBackAspectRatio ] is measured; same as max cap.
  static const double _kAsymBackImageAspectBeforeMeasure =
      _DictionaryItemWidgetState._kAsymBackImageAspectMax;

  Widget _buildCardFace(
    BuildContext context, {
    required String? languageCode,
    required bool isFrontFace,
    required DictionaryFacePresentationMode presentationMode,
    required bool includeTutorialWrappers,
    bool includeAsymmetricExpandFooter = false,
    bool asymBackMeasureRestOnly = false,
    bool asymFrontMeasureRestOnly = false,
  }) {
    final faceIdentity = isFrontFace ? 'front' : 'back';
    final faceContent = _buildSingleLanguageFaceContent(
      context,
      languageCode: languageCode,
      includeTutorialWrappers: includeTutorialWrappers,
      faceIdentity: faceIdentity,
      presentationMode: presentationMode,
      asymBackMeasureRestOnly: asymBackMeasureRestOnly,
      asymFrontMeasureRestOnly: asymFrontMeasureRestOnly,
    );

    // Immersion front fills hub height; explanation back should not stretch to
    // front height (leaves empty surface below content).
    final skipHubMinHeightStretch = widget.useHubScrollableFaces &&
        includeTutorialWrappers &&
        (presentationMode == DictionaryFacePresentationMode.immersion ||
            !isFrontFace);

    final Widget scrollOrPlain = widget.useHubScrollableFaces &&
            includeTutorialWrappers &&
            !skipHubMinHeightStretch
        ? LayoutBuilder(
            builder: (context, constraints) {
              final boundedMinHeight =
                  constraints.hasBoundedHeight && constraints.maxHeight.isFinite
                      ? constraints.maxHeight
                      : 0.0;
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                clipBehavior: Clip.hardEdge,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: constraints.maxWidth,
                    minHeight: boundedMinHeight,
                  ),
                  child: faceContent,
                ),
              );
            },
          )
        : faceContent;

    // Asymmetric back: use a scroll viewport with [NeverScrollableScrollPhysics] so tall content
    // does not trigger RenderFlex overflow; gestures still do not scroll the face.
    // Overlays: bottom gradient (collapsed) and collapse control (expanded); show-more when needed.
    final Widget paddedInner = widget.useHubScrollableFaces &&
            includeTutorialWrappers &&
            includeAsymmetricExpandFooter &&
            !isFrontFace
        ? LayoutBuilder(
            builder: (context, constraints) {
              final fh = _asymFrontIntrinsicHeight;
              final bh = _asymBackIntrinsicHeight;
              final needsExpandChrome = _needsAsymmetricExpandChrome(
                frontHeight: fh,
                backHeight: bh,
              );
              final hasBoundedHeight = constraints.hasBoundedHeight &&
                  constraints.maxHeight.isFinite;

              if (!hasBoundedHeight) {
                return SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.hardEdge,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: constraints.maxWidth,
                    ),
                    child: faceContent,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.hardEdge,
                        children: [
                          Positioned.fill(
                            child: _fadeOutBottom(
                              enabled: !_asymCardExpanded && needsExpandChrome,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  bottom: _asymCardExpanded
                                      ? _DictionaryItemWidgetState
                                          ._kAsymExpandStripHeight
                                      : 0,
                                ),
                                child: SingleChildScrollView(
                                  physics: const NeverScrollableScrollPhysics(),
                                  clipBehavior: Clip.hardEdge,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minWidth: constraints.maxWidth,
                                    ),
                                    child: faceContent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (_asymCardExpanded)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Material(
                                color: Colors.transparent,
                                child: Center(
                                  child: _buildAsymmetricExpandFooter(
                                    context,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!_asymCardExpanded && needsExpandChrome)
                    _buildAsymmetricExpandFooter(context),
                ],
              );
            },
          )
        : scrollOrPlain;

    return Container(
      key: ValueKey<String>(
        'dictionary_face_${isFrontFace ? 'front' : 'back'}_'
        '${languageCode ?? 'none'}_${presentationMode.name}_'
        '${includeTutorialWrappers ? 'visible' : 'measure'}',
      ),
      width: double.infinity,
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: widget.showImage
            ? Colors.transparent
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: widget.showImage
            ? null
            : Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.15),
                width: 1,
              ),
      ),
      child: widget.showImage
          ? (includeTutorialWrappers
              // The card's glow (its own photo's colours) behind the text.
              ? Stack(
                  children: [
                    Positioned.fill(
                      child: DictionaryItemCardGlow(chrome: _latchedChrome),
                    ),
                    paddedInner,
                  ],
                )
              : paddedInner)
          : Padding(
              padding: const EdgeInsets.all(kDictionaryCardHorizontalMargin),
              child: paddedInner,
            ),
    );
  }

  /// The collapsed back's text fades out over its last 40 px, onto the
  /// card's glow (a mask, not a band of surface colour). Always a mask, fully
  /// opaque when not [enabled], so expanding never remounts the face.
  Widget _fadeOutBottom({required bool enabled, required Widget child}) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.black,
          Colors.black,
          enabled ? const Color(0x05000000) : Colors.black,
        ],
        stops: [
          0,
          bounds.height > 0
              ? ((bounds.height - 40) / bounds.height).clamp(0.0, 1.0)
              : 0,
          1,
        ],
      ).createShader(bounds),
      child: child,
    );
  }
}
