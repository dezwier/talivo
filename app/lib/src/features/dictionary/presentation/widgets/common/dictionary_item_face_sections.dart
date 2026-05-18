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
              if (widget.showConceptInfo &&
                  dictionaryItemHasVisibleCenteredConceptMetadata(
                    chrome: _latchedChrome,
                    showTopicIcons: widget.showTopicIconsInCenteredMetadata,
                  )) ...[
                Center(
                  child: DictionaryItemCenteredConceptMetadata(
                    chrome: _latchedChrome,
                    showTopicIcons: widget.showTopicIconsInCenteredMetadata,
                    onTopicTap: widget.onTopicTap,
                    includeTutorialWrappers: includeTutorialWrappers,
                    tutorialConceptInfoKey: widget.tutorialConceptInfoKey,
                  ),
                ),
                SizedBox(
                  height: presentationMode ==
                          DictionaryFacePresentationMode.explanation
                      ? 10
                      : 10,
                ),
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
                const SizedBox(height: 10),
              ],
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
      return LayoutBuilder(
        builder: (context, constraints) {
          final hubIntrinsic = _hubCardFixedHeight();
          final compressImage = widget.useHubScrollableFaces &&
              !useCompactBackImageLayout &&
              hubIntrinsic != null &&
              constraints.hasBoundedHeight &&
              constraints.maxHeight.isFinite &&
              constraints.maxHeight > 0 &&
              constraints.maxHeight < hubIntrinsic - 0.5;
          final imageAspect = useCompactBackImageLayout
              ? (_asymComputedBackAspectRatio ??
                  _DictionaryItemFace._kAsymBackImageAspectBeforeMeasure)
              : 1.0;
          final lemmaBlock = Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              standardBackBottomPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showConceptInfo &&
                    dictionaryItemHasVisibleCenteredConceptMetadata(
                      chrome: _latchedChrome,
                      showTopicIcons: widget.showTopicIconsInCenteredMetadata,
                    )) ...[
                  Center(
                    child: DictionaryItemCenteredConceptMetadata(
                      chrome: _latchedChrome,
                      showTopicIcons: widget.showTopicIconsInCenteredMetadata,
                      onTopicTap: widget.onTopicTap,
                      includeTutorialWrappers: includeTutorialWrappers,
                      tutorialConceptInfoKey: widget.tutorialConceptInfoKey,
                    ),
                  ),
                  SizedBox(
                    height: presentationMode ==
                            DictionaryFacePresentationMode.explanation
                        ? 10
                        : 10,
                  ),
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
                  SizedBox(
                    height: presentationMode ==
                            DictionaryFacePresentationMode.explanation
                        ? 4
                        : 10,
                  ),
                ],
                ..._wrapLemmas(
                  [languageSection],
                  includeTutorialWrappers: includeTutorialWrappers,
                ),
                if (testingImmersionBottomSpacing > 0)
                  SizedBox(height: testingImmersionBottomSpacing),
              ],
            ),
          );

          if (compressImage) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, imageBox) {
                      final width = imageBox.maxWidth;
                      final height = imageBox.maxHeight;
                      if (width <= 0 || height <= 0) {
                        return const SizedBox.shrink();
                      }
                      // Full card width; height shrinks above keyboard (cover crop).
                      return SizedBox(
                        width: width,
                        height: height,
                        child: _buildCollectorImage(context),
                      );
                    },
                  ),
                ),
                lemmaBlock,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: imageAspect,
                child: _buildCollectorImage(context),
              ),
              lemmaBlock,
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showConceptInfo)
          wrapDictionaryItemConceptInfo(
            DictionaryItemOverviewConceptInfo(
              item: widget.item,
              onTopicTap: widget.onTopicTap,
            ),
            includeTutorialWrappers: includeTutorialWrappers,
            tutorialKey: widget.tutorialConceptInfoKey,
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

  Widget _buildCollectorImage(BuildContext context) {
    return DictionaryItemCollectorImage(
      chrome: _latchedChrome,
      motionRadians: _rotationAngle,
      onItemUpdated: widget.onItemUpdated,
      actionOverlay: _showActionOverlay ? _buildImageActionOverlay() : null,
    );
  }

  Widget _buildImageActionOverlay() {
    return DictionaryItemImageActionOverlay(
      onDismiss: _hideActionOverlay,
      editEnabled: widget.editEnabled,
      editDisabledMessage: widget.editDisabledMessage,
      onEdit: (_) async => _onEditActionTap(),
      onEditDisabled: (ctx) {
        if (widget.editDisabledMessage.isNotEmpty) {
          _showNeutralTooltipAbove(
            ctx,
            widget.editDisabledMessage,
            duration: const Duration(seconds: 5),
          );
        }
      },
      learnEnabled: widget.learnEnabled,
      learnDisabledMessage: widget.learnDisabledMessage,
      onLearn: _onLearnActionTap,
      onLearnDisabled: (ctx) {
        if (widget.learnDisabledMessage.isNotEmpty) {
          _showNeutralTooltipAbove(ctx, widget.learnDisabledMessage);
        }
      },
      reportEnabled: widget.reportEnabled,
      reportDisabledMessage: widget.reportDisabledMessage,
      onReport: (_) async => _onReportActionTap(),
      onReportDisabled: (ctx) {
        if (widget.reportDisabledMessage.isNotEmpty) {
          _showNeutralTooltipAbove(ctx, widget.reportDisabledMessage);
        }
      },
    );
  }

  List<Widget> _wrapLemmas(
    List<Widget> children, {
    required bool includeTutorialWrappers,
  }) {
    return wrapDictionaryItemLemmas(
      children,
      includeTutorialWrappers: includeTutorialWrappers,
      tutorialKey: widget.tutorialLemmasKey,
    );
  }
}
