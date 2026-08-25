part of 'dictionary_item.dart';

extension _DictionaryItemFaceSections on _DictionaryItemWidgetState {
  Widget _buildSingleLanguageFaceContent(
    BuildContext context, {
    required String? languageCode,
    required bool includeTutorialWrappers,
    required String faceIdentity,
    required DictionaryFacePresentationMode presentationMode,
    bool asymBackMeasureRestOnly = false,
    bool asymFrontMeasureRestOnly = false,
  }) {
    final languageSection = _buildSingleLanguageSection(
      context,
      languageCode: languageCode,
      faceIdentity: faceIdentity,
      includeTutorialWrappers: includeTutorialWrappers,
      presentationMode: presentationMode,
    );
    if (widget.showImage) {
      const compactBackBottomPadding = 16.0;
      const standardBackBottomPadding = 16.0;
      const testingImmersionBottomSpacing = 0.0;
      if (asymFrontMeasureRestOnly) {
        return _buildFaceTextBelowImage(
          context,
          languageSection: languageSection,
          includeTutorialWrappers: includeTutorialWrappers,
          presentationMode: presentationMode,
          standardBackBottomPadding: standardBackBottomPadding,
          testingImmersionBottomSpacing: testingImmersionBottomSpacing,
        );
      }
      final compactImageBack =
          presentationMode == DictionaryFacePresentationMode.explanation &&
              faceIdentity == 'back';
      final testingImmersionBack = widget.flashcardFacePair.isTestingStack &&
          presentationMode == DictionaryFacePresentationMode.immersion &&
          faceIdentity == 'back';
      final lessonReproductionBackCompact =
          widget.dismissKeyboardOnInteraction &&
              presentationMode == DictionaryFacePresentationMode.reproduction &&
              faceIdentity == 'back';
      final useCompactBackImageLayout = compactImageBack ||
          testingImmersionBack ||
          lessonReproductionBackCompact;
      if (useCompactBackImageLayout && asymBackMeasureRestOnly) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            kDictionaryCardHorizontalMargin,
            0,
            kDictionaryCardHorizontalMargin,
            compactBackBottomPadding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: testingImmersionBottomSpacing),
            ],
          ),
        );
      }
      final imageAspectRatio = useCompactBackImageLayout
          ? (_asymComputedBackAspectRatio ??
              _DictionaryItemFace._kAsymBackImageAspectBeforeMeasure)
          : 1.0;
      final textBelowImage = _buildFaceTextBelowImage(
        context,
        languageSection: languageSection,
        includeTutorialWrappers: includeTutorialWrappers,
        presentationMode: presentationMode,
        standardBackBottomPadding: standardBackBottomPadding,
        testingImmersionBottomSpacing: testingImmersionBottomSpacing,
      );
      // Only fill a measured shell. Before measure, a lesson [Expanded] parent
      // reports leftover viewport height and would stretch the image (and steal
      // flip taps via the inner [SingleChildScrollView]).
      final compressImageInBoundedHub = widget.useHubScrollableFaces &&
          includeTutorialWrappers &&
          !useCompactBackImageLayout &&
          _hubCardFixedHeight() != null;
      if (compressImageInBoundedHub) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final hasBoundedHeight = constraints.hasBoundedHeight &&
                constraints.maxHeight.isFinite &&
                constraints.maxHeight > 0;
            if (!hasBoundedHeight) {
              return _buildFixedAspectImageFaceColumn(
                context,
                imageAspectRatio: imageAspectRatio,
                textBelowImage: textBelowImage,
                includeActionOverlay: includeTutorialWrappers,
              );
            }
            final w = constraints.maxWidth;
            final maxH = constraints.maxHeight;
            if (w <= 0 || maxH <= 0) {
              return const SizedBox.shrink();
            }
            if (faceIdentity == 'front') {
              final imageHeight = _boundedHubFrontImageHeight(
                width: w,
                maxHeight: maxH,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: w,
                    height: imageHeight,
                    child: _buildCollectorImage(
                      context,
                      includeActionOverlay: includeTutorialWrappers,
                    ),
                  ),
                  Flexible(
                    fit: FlexFit.loose,
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: textBelowImage,
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, imageConstraints) {
                      final iw = imageConstraints.maxWidth;
                      final ih = imageConstraints.maxHeight;
                      if (iw <= 0 || ih <= 0) {
                        return const SizedBox.shrink();
                      }
                      final side = math.min(iw, ih);
                      return Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          width: iw,
                          height: side,
                          child: _buildCollectorImage(
                            context,
                            includeActionOverlay: includeTutorialWrappers,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: textBelowImage,
                  ),
                ),
              ],
            );
          },
        );
      }
      return _buildFixedAspectImageFaceColumn(
        context,
        imageAspectRatio: imageAspectRatio,
        textBelowImage: textBelowImage,
        includeActionOverlay: includeTutorialWrappers,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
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

  Widget _buildFixedAspectImageFaceColumn(
    BuildContext context, {
    required double imageAspectRatio,
    required Widget textBelowImage,
    required bool includeActionOverlay,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: imageAspectRatio,
          child: _buildCollectorImage(
            context,
            includeActionOverlay: includeActionOverlay,
          ),
        ),
        textBelowImage,
      ],
    );
  }

  Widget _buildFaceTextBelowImage(
    BuildContext context, {
    required Widget languageSection,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
    required double standardBackBottomPadding,
    required double testingImmersionBottomSpacing,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        kDictionaryCardHorizontalMargin,
        0,
        kDictionaryCardHorizontalMargin,
        standardBackBottomPadding,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
              height:
                  presentationMode == DictionaryFacePresentationMode.explanation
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
            SizedBox(
              height:
                  presentationMode == DictionaryFacePresentationMode.explanation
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
  }

  Widget _buildSingleLanguageSection(
    BuildContext context, {
    required String? languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
  }) {
    if (languageCode == null || languageCode.trim().isEmpty) {
      return DictionaryItemPlaceholderBuilders.buildMissingLanguageSection(
        context,
      );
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
      context: context,
      languageCode: normalized,
      conceptId: widget.item.conceptId,
    );
  }

  Widget _buildPlaceholderSection({
    required BuildContext context,
    required String languageCode,
    required int conceptId,
  }) {
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    final isGenerating = widget.isLemmaGenerationInProgress ||
        _generatingMissingLemmaKeys.contains(stateKey);
    final canGenerate = widget.onGenerateMissingLemma != null &&
        !widget.isLemmaGenerationInProgress;
    return DictionaryItemPlaceholderBuilders.buildPlaceholderSection(
      context: context,
      languageCode: languageCode,
      showGenerateButton: canGenerate,
      isGenerating: isGenerating,
      onGeneratePressed: widget.onGenerateMissingLemma == null
          ? null
          : () => _onGenerateMissingLemma(
                conceptId: conceptId,
                languageCode: languageCode,
              ),
    );
  }

  Future<void> _onGenerateMissingLemma({
    required int conceptId,
    required String languageCode,
  }) async {
    final callback = widget.onGenerateMissingLemma;
    if (callback == null) return;
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    if (_generatingMissingLemmaKeys.contains(stateKey)) return;
    _setMissingLemmaGeneration(stateKey, isGenerating: true);
    try {
      await callback(conceptId, languageCode);
      if (!mounted) return;
      _markAwaitingAutoGrammarForConcept(conceptId);
    } finally {
      if (mounted) {
        _setMissingLemmaGeneration(stateKey, isGenerating: false);
      }
    }
  }

  Widget _buildCollectorImage(
    BuildContext context, {
    required bool includeActionOverlay,
  }) {
    return DictionaryItemCollectorImage(
      chrome: _latchedChrome,
      motionRadians: _rotationAngle,
      onItemUpdated: widget.onItemUpdated,
      actionOverlay: _showActionOverlay && includeActionOverlay
          ? _buildImageActionOverlay()
          : null,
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

  /// Front immersion image height tracks card height minus measured lemma chrome
  /// so grammar expand on the explanation back zooms the front image in.
  double _boundedHubFrontImageHeight({
    required double width,
    required double maxHeight,
  }) {
    final frontRest = _asymFrontRestIntrinsicHeight;
    if (frontRest != null && frontRest > 0 && maxHeight > frontRest + 1) {
      return maxHeight - frontRest;
    }
    return math.min(width, maxHeight);
  }
}
