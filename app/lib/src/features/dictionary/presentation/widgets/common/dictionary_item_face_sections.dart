part of 'dictionary_item.dart';

extension _DictionaryItemFaceSections on _DictionaryItemWidgetState {
  Widget _buildSingleLanguageFaceContent(
    BuildContext context, {
    required String? languageCode,
    required bool includeTutorialWrappers,
    required String faceIdentity,
    required DictionaryFacePresentationMode presentationMode,
    bool asymBackMeasureRestOnly = false,
  }) {
    final languageSection = _buildSingleLanguageSection(
      context,
      languageCode: languageCode,
      faceIdentity: faceIdentity,
      includeTutorialWrappers: includeTutorialWrappers,
      presentationMode: presentationMode,
    );
    if (widget.showImage) {
      final compactImageBack =
          presentationMode == DictionaryFacePresentationMode.explanation &&
              faceIdentity == 'back';
      final testingImmersionBack = widget.flashcardFacePair.isTestingStack &&
          presentationMode == DictionaryFacePresentationMode.immersion &&
          faceIdentity == 'back';
      final testingImmersionBottomSpacing = testingImmersionBack ? 0.0 : 0.0;
      final compactBackBottomPadding =
          compactImageBack ? 0.0 : (testingImmersionBack ? 8.0 : 16.0);
      final standardBackBottomPadding =
          compactImageBack ? 8.0 : (testingImmersionBack ? 8.0 : 16.0);
      final useCompactBackImageLayout =
          compactImageBack || testingImmersionBack;
      if (useCompactBackImageLayout && asymBackMeasureRestOnly) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            compactBackBottomPadding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showConceptInfo)
                Center(
                  child: _buildCenteredConceptMetadata(
                    context,
                    includeTutorialWrappers: includeTutorialWrappers,
                  ),
                ),
              if (widget.showConceptInfo)
                SizedBox(
                  height: presentationMode ==
                          DictionaryFacePresentationMode.explanation
                      ? 10
                      : 10,
                ),
              if (widget.showConceptInfo)
                Center(
                  child: SizedBox(
                    width: 180,
                    child: Row(
                      children: [
                        Expanded(
                          child: Divider(
                            height: 1,
                            thickness: 0.8,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.12),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.circle,
                            size: 4,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.22),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            height: 1,
                            thickness: 0.8,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (widget.showConceptInfo) const SizedBox(height: 10),
              ..._wrapLemmas(
                [languageSection],
                includeTutorialWrappers: includeTutorialWrappers,
              ),
              if (testingImmersionBottomSpacing > 0)
                SizedBox(height: testingImmersionBottomSpacing),
            ],
          ),
        );
      }
      final useExpandedHubImmersionImage = widget.useHubScrollableFaces &&
          includeTutorialWrappers &&
          presentationMode == DictionaryFacePresentationMode.immersion &&
          !testingImmersionBack;
      return LayoutBuilder(
        builder: (context, constraints) {
          final canUseExpandedImage = useExpandedHubImmersionImage &&
              constraints.hasBoundedHeight &&
              constraints.maxHeight.isFinite;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (canUseExpandedImage)
                Expanded(
                  child: _buildCollectorImage(
                    context,
                  ),
                )
              else
                AspectRatio(
                  aspectRatio: useCompactBackImageLayout
                      ? (_asymComputedBackAspectRatio ??
                          _DictionaryItemFace._kAsymBackImageAspectBeforeMeasure)
                      : 1.0,
                  child: _buildCollectorImage(
                    context,
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  standardBackBottomPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.showConceptInfo)
                      Center(
                        child: _buildCenteredConceptMetadata(
                          context,
                          includeTutorialWrappers: includeTutorialWrappers,
                        ),
                      ),
                    if (widget.showConceptInfo)
                      SizedBox(
                        height: presentationMode ==
                                DictionaryFacePresentationMode.explanation
                            ? 10
                            : 10,
                      ),
                    if (widget.showConceptInfo)
                      Center(
                        child: SizedBox(
                          width: 180,
                          child: Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.12),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Icon(
                                  Icons.circle,
                                  size: 4,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.22),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (widget.showConceptInfo)
                      SizedBox(
                        height: presentationMode ==
                                DictionaryFacePresentationMode.explanation
                            ? 4
                            : 10,
                      ),
                    ..._wrapLemmas(
                      [languageSection],
                      includeTutorialWrappers: includeTutorialWrappers,
                    ),
                    if (testingImmersionBottomSpacing > 0)
                      SizedBox(height: testingImmersionBottomSpacing),
                  ],
                ),
              ),
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showConceptInfo)
          _wrapConceptInfo(
            DictionaryItemOverviewConceptInfo(
              item: widget.item,
              onTopicTap: widget.onTopicTap,
            ),
            includeTutorialWrappers: includeTutorialWrappers,
          ),
        if (widget.showConceptInfo) const SizedBox(height: 12),
        ..._wrapLemmas(
          [languageSection],
          includeTutorialWrappers: includeTutorialWrappers,
        ),
      ],
    );
  }

  Widget _buildSingleLanguageSection(
    BuildContext context, {
    required String? languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
  }) {
    if (languageCode == null || languageCode.trim().isEmpty) {
      return _buildMissingLanguageSection(context);
    }
    final normalized = languageCode.trim().toLowerCase();
    final card = widget.item.getCardByLanguage(languageCode.trim()) ??
        widget.item.getCardByLanguage(normalized);
    if (card != null) {
      return _buildLanguageSection(
        context,
        card: card,
        languageCode: card.languageCode,
        faceIdentity: faceIdentity,
        includeTutorialWrappers: includeTutorialWrappers,
        presentationMode: presentationMode,
        lemmaAudioAutoPlay: widget.autoPlayImmersionFaceAudio &&
            presentationMode == DictionaryFacePresentationMode.immersion,
      );
    }
    return _buildPlaceholderSection(
      context,
      languageCode: normalized,
      conceptId: widget.item.conceptId,
    );
  }

  Widget _wrapConceptInfo(
    Widget child, {
    required bool includeTutorialWrappers,
  }) {
    if (!includeTutorialWrappers || widget.tutorialConceptInfoKey == null) {
      return child;
    }
    return RepaintBoundary(key: widget.tutorialConceptInfoKey, child: child);
  }

  List<Widget> _wrapLemmas(
    List<Widget> children, {
    required bool includeTutorialWrappers,
  }) {
    if (!includeTutorialWrappers || widget.tutorialLemmasKey == null) {
      return children;
    }
    return [
      RepaintBoundary(
        key: widget.tutorialLemmasKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    ];
  }
}
