part of 'dictionary_item.dart';

extension _DictionaryItemFace on _DictionaryItemWidgetState {
  static const Color _evaluationSuccessColor = Color(0xFF3B7A57);
  static const Color _evaluationErrorColor = Color(0xFF8C4A4A);
  static const Color _evaluationNeutralColor = Color(0xFF5F6B7A);

  Widget _buildDummyCardImage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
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

  Widget _buildCollectorImage(
    BuildContext context,
  ) {
    final fadeColor = Theme.of(context).colorScheme.surface;
    final fadeStops = _DictionaryItemWidgetState._imageBottomFadeStopFactors
        .map((factor) =>
            factor * _DictionaryItemWidgetState._imageBottomFadePortion)
        .toList(growable: false);

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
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
          if (widget.showConceptInfo)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(1.0, -1.0),
                      radius: 0.72,
                      colors: [
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.66),
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.34),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.24, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          if (_showActionOverlay)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _hideActionOverlay,
                child: Center(
                  child: Builder(
                    builder: (context) {
                      final l10n = AppLocalizations.of(context)!;
                      final theme = Theme.of(context);

                      Widget circleAction({
                        required bool enabled,
                        required String enabledTooltip,
                        required String disabledHint,
                        required IconData icon,
                        required VoidCallback onEnabled,
                        required void Function(BuildContext buttonContext)
                            onDisabled,
                      }) {
                        final iconColor = enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.38);
                        final tip = enabled ? enabledTooltip : disabledHint;
                        return Tooltip(
                          message: tip.isNotEmpty ? tip : enabledTooltip,
                          child: Semantics(
                            button: true,
                            enabled: enabled,
                            label: tip.isNotEmpty ? tip : enabledTooltip,
                            child: Builder(
                              builder: (buttonContext) {
                                return Material(
                                  color: theme.colorScheme.surface
                                      .withValues(alpha: 0.94),
                                  shape: const CircleBorder(),
                                  elevation: 8,
                                  shadowColor:
                                      Colors.black.withValues(alpha: 0.35),
                                  child: InkWell(
                                    onTap: () {
                                      if (enabled) {
                                        onEnabled();
                                      } else {
                                        onDisabled(buttonContext);
                                      }
                                    },
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: Opacity(
                                        opacity: enabled ? 1 : 0.5,
                                        child: Icon(
                                          icon,
                                          size: 24,
                                          color: iconColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      }

                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          circleAction(
                            enabled: widget.editEnabled,
                            enabledTooltip: l10n.commonEditButton,
                            disabledHint: widget.editDisabledMessage,
                            icon: Icons.settings_rounded,
                            onEnabled: _onEditActionTap,
                            onDisabled: (ctx) {
                              if (widget.editDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.editDisabledMessage,
                                  duration: const Duration(seconds: 5),
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 12),
                          circleAction(
                            enabled: widget.learnEnabled,
                            enabledTooltip: l10n.learnStartLesson,
                            disabledHint: widget.learnDisabledMessage,
                            icon: Icons.school_rounded,
                            onEnabled: _onLearnActionTap,
                            onDisabled: (ctx) {
                              if (widget.learnDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.learnDisabledMessage,
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 12),
                          circleAction(
                            enabled: widget.reportEnabled,
                            enabledTooltip: l10n.dictionaryLongPressReport,
                            disabledHint: widget.reportDisabledMessage,
                            icon: Icons.flag_outlined,
                            onEnabled: _onReportActionTap,
                            onDisabled: (ctx) {
                              if (widget.reportDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.reportDisabledMessage,
                                );
                              }
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String? _conceptMetaText() {
    final attribution = widget.item.conceptAttribution?.trim();
    if (attribution != null && attribution.isNotEmpty) {
      return attribution;
    }
    if (widget.item.photoCreatedAt != null) {
      return DateFormat('dd-MM-yyyy').format(widget.item.photoCreatedAt!);
    }
    return null;
  }

  Widget _buildCenteredConceptMetadata(
    BuildContext context, {
    required bool includeTutorialWrappers,
  }) {
    final metaText = _conceptMetaText();
    final showTopicIcons = widget.showTopicIconsInCenteredMetadata;
    final hasTopics = showTopicIcons && widget.item.topics.isNotEmpty;
    if (!hasTopics && metaText == null) return const SizedBox.shrink();

    final baseColor = Theme.of(context).colorScheme.onSurface;
    final topicWidgets = hasTopics
        ? widget.item.topics.map<Widget>((topic) {
            final icon =
                topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                    ? topic['icon'] as String
                    : '📁';
            final iconWidget = Text(
              icon,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 18,
                  ),
            );
            if (widget.onTopicTap == null) return iconWidget;
            return InkWell(
              onTap: () => widget.onTopicTap!(topic),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 1),
                child: iconWidget,
              ),
            );
          }).toList(growable: false)
        : const <Widget>[];

    return _wrapConceptInfo(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 3,
            runSpacing: 4,
            children: [
              ...topicWidgets,
              if (hasTopics && metaText != null)
                Text(
                  '•',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: baseColor.withValues(alpha: 0.62),
                      ),
                ),
              if (metaText != null)
                Text(
                  metaText,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: baseColor.withValues(alpha: 0.62),
                      ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 180,
            child: Row(
              children: [
                Expanded(
                  child: Divider(
                    height: 1,
                    thickness: 0.8,
                    color: baseColor.withValues(alpha: 0.12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.circle,
                    size: 4,
                    color: baseColor.withValues(alpha: 0.2),
                  ),
                ),
                Expanded(
                  child: Divider(
                    height: 1,
                    thickness: 0.8,
                    color: baseColor.withValues(alpha: 0.12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      includeTutorialWrappers: includeTutorialWrappers,
    );
  }

  String? _resolveFaceLanguageCode({required bool isFront}) {
    // Front/back must follow visibility selection order exactly.
    // Selection order convention:
    // - first selected language -> back
    // - second selected language -> front
    //
    // This keeps the default startup behavior (native first, learning second)
    // as native-on-back and learning-on-front, while allowing any two chosen
    // languages to drive face rendering without native/learning overrides.
    final orderedVisibleCodes = <String>[];
    for (final rawCode in widget.languagesToShow) {
      final normalized = rawCode.trim().toLowerCase();
      if (normalized.isEmpty || orderedVisibleCodes.contains(normalized)) {
        continue;
      }
      orderedVisibleCodes.add(normalized);
    }

    if (orderedVisibleCodes.isNotEmpty) {
      if (orderedVisibleCodes.length == 1) {
        return orderedVisibleCodes.first;
      }
      return isFront ? orderedVisibleCodes[1] : orderedVisibleCodes.first;
    }

    // Defensive fallback for unexpected states (e.g. empty visibility list).
    final cardCodes = widget.item.cards
        .map((card) => card.languageCode.trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (cardCodes.isEmpty) return null;
    return cardCodes.first;
  }

  Widget _buildCardFace(
    BuildContext context, {
    required String? languageCode,
    required bool isFrontFace,
    required bool includeTutorialWrappers,
  }) {
    final faceIdentity = isFrontFace ? 'front' : 'back';
    final faceContent = _buildSingleLanguageFaceContent(
      context,
      languageCode: languageCode,
      includeTutorialWrappers: includeTutorialWrappers,
      faceIdentity: faceIdentity,
    );
    return Container(
      key: ValueKey<String>(
        'dictionary_face_${isFrontFace ? 'front' : 'back'}_'
        '${languageCode ?? 'none'}_'
        '${includeTutorialWrappers ? 'visible' : 'measure'}',
      ),
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: faceContent,
      ),
    );
  }

  Widget _buildSingleLanguageFaceContent(
    BuildContext context, {
    required String? languageCode,
    required bool includeTutorialWrappers,
    required String faceIdentity,
  }) {
    final languageSection = _buildSingleLanguageSection(
      context,
      languageCode: languageCode,
      faceIdentity: faceIdentity,
      includeTutorialWrappers: includeTutorialWrappers,
    );
    if (widget.showImage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.0,
            child: _buildCollectorImage(context),
          ),
          if (widget.showConceptInfo) ...[
            const SizedBox(height: 6),
            Center(
              child: _buildCenteredConceptMetadata(
                context,
                includeTutorialWrappers: includeTutorialWrappers,
              ),
            ),
          ],
          const SizedBox(height: 10),
          ..._wrapLemmas(
            [languageSection],
            includeTutorialWrappers: includeTutorialWrappers,
          ),
        ],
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
        lemmaAudioAutoPlay:
            faceIdentity == 'front' && widget.autoPlayFrontFaceAudio,
      );
    }
    return _buildPlaceholderSection(
      context,
      languageCode: normalized,
      conceptId: widget.item.conceptId,
    );
  }

  Widget _buildMissingLanguageSection(BuildContext context) {
    return Text(
      'Language unavailable for this side',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            fontStyle: FontStyle.italic,
          ),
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

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    bool forceMutedTitle = false,
    bool lemmaAudioAutoPlay = false,
  }) {
    final normalizedLanguageCode = languageCode.trim().toLowerCase();
    final showGender =
        widget.languagesWithGender.contains(normalizedLanguageCode);
    final showArticle =
        widget.languagesWithMultipleArticles.contains(normalizedLanguageCode);
    final evaluation = widget.evaluationData;
    final appliesEvaluation = evaluation != null &&
        evaluation.languageCode.trim().toLowerCase() == normalizedLanguageCode;
    final evaluationPrimaryText = appliesEvaluation
        ? (evaluation.isNeutral
            ? evaluation.correctText.trim()
            : evaluation.isSuccess
                ? evaluation.correctText.trim()
                : evaluation.layout == DictionaryItemEvaluationLayout.stacked
                    ? evaluation.correctText.trim()
                    : evaluation.enteredText.trim())
        : null;
    final evaluationPrimaryColor = appliesEvaluation
        ? (evaluation.isNeutral
            ? _evaluationNeutralColor
            : evaluation.isSuccess
                ? _evaluationSuccessColor
                : evaluation.layout == DictionaryItemEvaluationLayout.stacked
                    ? _evaluationSuccessColor
                    : _evaluationErrorColor)
        : null;
    final evaluationSecondaryText = appliesEvaluation &&
            !evaluation.isSuccess &&
            !evaluation.isNeutral &&
            evaluation.layout != DictionaryItemEvaluationLayout.stacked
        ? evaluation.correctText.trim()
        : null;
    final evaluationSecondaryColor =
        appliesEvaluation && !evaluation.isSuccess && !evaluation.isNeutral
            ? _evaluationSuccessColor
            : null;
    final evaluationStacked = appliesEvaluation &&
        !evaluation.isSuccess &&
        !evaluation.isNeutral &&
        evaluation.layout == DictionaryItemEvaluationLayout.stacked;

    final grammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: languageCode,
      cardId: card.id,
    );
    final isBackAsymmetric =
        widget.asymmetricDictionaryFaces && faceIdentity == 'back';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LanguageLemmaWidget(
          key: ValueKey<String>(
            'dictionary_lemma_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
          ),
          card: card,
          languageCode: languageCode,
          targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
          enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
          showDescription:
              isBackAsymmetric ? false : widget.showDescription,
          showExtraInfo: widget.showExtraInfo,
          showIpa: !isBackAsymmetric,
          showGender: showGender,
          showArticle: showArticle,
          centeredLayout: true,
          mutedTitle: forceMutedTitle,
          showGrammarTags: false,
          showAudio: !isBackAsymmetric,
          showGrammarBreakdownButton: !widget.asymmetricDictionaryFaces,
          lemmaAudioAutoPlay: lemmaAudioAutoPlay,
          titlePrimaryOverride: evaluationPrimaryText,
          titlePrimaryColor: evaluationPrimaryColor,
          titleSecondaryOverride: evaluationSecondaryText,
          titleSecondaryColor: evaluationSecondaryColor,
          forceSecondaryOnNewLine: evaluationStacked,
          forceSecondaryInline: appliesEvaluation &&
              evaluation.layout == DictionaryItemEvaluationLayout.sideBySide,
          suppressCardScriptTexts: appliesEvaluation,
          topLineOverride: appliesEvaluation &&
                  !evaluation.isSuccess &&
                  !evaluation.isNeutral &&
                  evaluation.layout == DictionaryItemEvaluationLayout.stacked
              ? evaluation.enteredText.trim()
              : null,
          topLineColor: appliesEvaluation &&
                  !evaluation.isSuccess &&
                  evaluation.layout == DictionaryItemEvaluationLayout.stacked
              ? _evaluationErrorColor
              : null,
          initialExpandedGrammarItems:
              _grammarExpandedByFaceKey[grammarStateKey],
          onGrammarExpandedItemsChanged: includeTutorialWrappers
              ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
              : null,
        ),
        if (isBackAsymmetric) ...[
          const SizedBox(height: 10),
          DictionaryBackGrammarSection(
            learningCard: widget.item.getCardByLanguage(
              (widget.targetLanguageCode ?? '').trim(),
            ),
            onRefreshConcept: () async {
              final cb = widget.onRefreshConcept;
              if (cb != null) await cb(widget.item.conceptId);
            },
          ),
        ],
        if (card.grammarTags.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildGrammarTagsRow(
            context,
            grammarTags: card.grammarTags,
            learningLanguageCode: languageCode,
          ),
        ],
        // Notes
        if (card.notes != null && card.notes!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    HtmlEntityDecoder.decode(card.notes!),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaceholderSection(
    BuildContext context, {
    required String languageCode,
    required int conceptId,
  }) {
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    final isGenerating = _generatingMissingLemmaKeys.contains(stateKey);
    return MissingLemmaRow(
      languageCode: languageCode,
      centeredLayout: true,
      showGenerateButton: widget.onGenerateMissingLemma != null,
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
    } finally {
      if (!mounted) return;
      _setMissingLemmaGeneration(stateKey, isGenerating: false);
    }
  }
}
