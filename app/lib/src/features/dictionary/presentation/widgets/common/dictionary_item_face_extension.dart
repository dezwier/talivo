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
  }) {
    final faceIdentity = isFrontFace ? 'front' : 'back';
    final faceContent = _buildSingleLanguageFaceContent(
      context,
      languageCode: languageCode,
      includeTutorialWrappers: includeTutorialWrappers,
      faceIdentity: faceIdentity,
      presentationMode: presentationMode,
      asymBackMeasureRestOnly: asymBackMeasureRestOnly,
    );

    final skipHubFaceScroll = widget.useHubScrollableFaces &&
        includeTutorialWrappers &&
        (presentationMode == DictionaryFacePresentationMode.immersion ||
            presentationMode == DictionaryFacePresentationMode.reproduction);

    final Widget scrollOrPlain = widget.useHubScrollableFaces &&
            includeTutorialWrappers &&
            !skipHubFaceScroll
        ? LayoutBuilder(
            builder: (context, constraints) {
              final boundedMinHeight = constraints.hasBoundedHeight &&
                      constraints.maxHeight.isFinite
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
              final needsExpandChrome =
                  fh != null && bh != null && bh > fh + 20;

              if (!needsExpandChrome && !_asymCardExpanded) {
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

              final theme = Theme.of(context);
              final surface = theme.colorScheme.surface;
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
                          if (!_asymCardExpanded && needsExpandChrome)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 40,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        surface.withValues(alpha: 0),
                                        surface.withValues(alpha: 0.98),
                                      ],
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
                  if (!_asymCardExpanded) _buildAsymmetricExpandFooter(context),
                ],
              );
            },
          )
        : scrollOrPlain;

    final surface = Theme.of(context).colorScheme.surface;
    return Container(
      key: ValueKey<String>(
        'dictionary_face_${isFrontFace ? 'front' : 'back'}_'
        '${languageCode ?? 'none'}_${presentationMode.name}_'
        '${includeTutorialWrappers ? 'visible' : 'measure'}',
      ),
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        // Shell [DecoratedBox] in [DictionaryItemWidget] owns surface + shadow.
        color: widget.showImage ? Colors.transparent : surface,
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
        boxShadow: widget.showImage
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  spreadRadius: 0.2,
                  offset: const Offset(0, 0),
                ),
              ],
      ),
      child: widget.showImage
          ? paddedInner
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: paddedInner,
            ),
    );
  }

}
