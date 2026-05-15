part of 'dictionary_item.dart';
extension _DictionaryItemFaceLanguageSection on _DictionaryItemWidgetState {
  bool _isNativeLanguageCode(String normalizedLanguageCode) {
    final src = (widget.sourceLanguageCode ?? '').trim().toLowerCase();
    if (src.isNotEmpty) return normalizedLanguageCode == src;
    final fromAuth = context
        .read<AuthProvider?>()
        ?.currentUser
        ?.langNative
        .trim()
        .toLowerCase();
    return fromAuth != null &&
        fromAuth.isNotEmpty &&
        normalizedLanguageCode == fromAuth;
  }

  bool _nativeShowsDefaultScriptOnlyOnFace(
    String normalizedLanguageCode,
    DictionaryFacePresentationMode presentationMode,
  ) {
    if (presentationMode != DictionaryFacePresentationMode.explanation &&
        presentationMode != DictionaryFacePresentationMode.reproduction) {
      return false;
    }
    return _isNativeLanguageCode(normalizedLanguageCode);
  }

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
    bool forceMutedTitle = false,
    bool lemmaAudioAutoPlay = false,
  }) {
    final normalizedLanguageCode = languageCode.trim().toLowerCase();
    final learningNorm = (widget.targetLanguageCode ?? '').trim().toLowerCase();
    final useFrontLearningTitleOverride = faceIdentity == 'front' &&
        presentationMode == DictionaryFacePresentationMode.immersion &&
        learningNorm.isNotEmpty &&
        normalizedLanguageCode == learningNorm;
    final frontLearningTitleOverrideBuilder = useFrontLearningTitleOverride
        ? widget.frontLearningTitleOverrideBuilder
        : null;
    final showGender =
        widget.languagesWithGender.contains(normalizedLanguageCode);
    final showArticle =
        widget.languagesWithMultipleArticles.contains(normalizedLanguageCode);
    final evaluation = widget.evaluationData;
    bool langMatchesEval(String norm) => _faceLangMatchesEval(evaluation, norm);
    String? evalPrimary(bool applies) => _faceLangEvalPrimary(evaluation, applies);
    Color? evalPrimaryColor(bool applies) =>
        _faceLangEvalPrimaryColor(evaluation, applies);
    String? evalSecondary(bool applies) => _faceLangEvalSecondary(evaluation, applies);
    Color? evalSecondaryColor(bool applies) =>
        _faceLangEvalSecondaryColor(evaluation, applies);
    bool evalStacked(bool applies) => _faceLangEvalStacked(evaluation, applies);
    String? evalTopLine(bool applies) => _faceLangEvalTopLine(evaluation, applies);
    Color? evalTopLineColor(bool applies) =>
        _faceLangEvalTopLineColor(evaluation, applies);
    bool evalForceSecondaryInline(bool applies) =>
        _faceLangEvalForceSecondaryInline(evaluation, applies);

    final grammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: languageCode,
      cardId: card.id,
    );
    final isExplanationFace =
        presentationMode == DictionaryFacePresentationMode.explanation;
    final nativeDefaultScriptOnly =
        _nativeShowsDefaultScriptOnlyOnFace(
      normalizedLanguageCode,
      presentationMode,
    );

    if (isExplanationFace) {
      const explanationWordTitleScale = 1.18;
      bool asymBackLemmaExtraInfo(String rowLangCode) {
        final src = (widget.sourceLanguageCode ?? '').trim().toLowerCase();
        if (src.isEmpty) return widget.showExtraInfo;
        if (rowLangCode.trim().toLowerCase() == src) return false;
        return widget.showExtraInfo;
      }

      final learningRaw = (widget.targetLanguageCode ?? '').trim();
      final learningNorm = learningRaw.toLowerCase();
      final learningCard = learningRaw.isEmpty
          ? null
          : widget.item.getCardByLanguage(learningRaw) ??
              widget.item.getCardByLanguage(learningNorm);
      final showLearningRow = learningCard != null &&
          learningRaw.isNotEmpty &&
          learningNorm != normalizedLanguageCode;

      final learningApplies = langMatchesEval(learningNorm);
      final nativeApplies = langMatchesEval(normalizedLanguageCode);
      final learningMutedColor =
          Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.58);

      final learnShowGender = widget.languagesWithGender.contains(learningNorm);
      final learnShowArticle =
          widget.languagesWithMultipleArticles.contains(learningNorm);

      late final List<Widget> lemmaBlocks;
      if (showLearningRow) {
        final lc = learningCard;
        lemmaBlocks = [
          _buildExplanationBilingualLemmaBlock(
            context: context,
            card: card,
            learningCard: lc,
            languageCode: languageCode,
            learningRaw: learningRaw,
            faceIdentity: faceIdentity,
            includeTutorialWrappers: includeTutorialWrappers,
            forceMutedTitle: forceMutedTitle,
            explanationWordTitleScale: explanationWordTitleScale,
            nativeDefaultScriptOnly: nativeDefaultScriptOnly,
            showGender: showGender,
            showArticle: showArticle,
            learnShowGender: learnShowGender,
            learnShowArticle: learnShowArticle,
            grammarStateKey: grammarStateKey,
            asymBackLemmaExtraInfoNative: asymBackLemmaExtraInfo(languageCode),
            evaluation: evaluation,
            nativeApplies: nativeApplies,
            learningApplies: learningApplies,
            learningMutedColor: learningMutedColor,
            evalPrimary: evalPrimary,
            evalPrimaryColor: evalPrimaryColor,
            evalSecondary: evalSecondary,
            evalSecondaryColor: evalSecondaryColor,
            evalStacked: evalStacked,
            evalTopLine: evalTopLine,
            evalTopLineColor: evalTopLineColor,
            evalForceSecondaryInline: evalForceSecondaryInline,
            langMatchesEval: langMatchesEval,
          ),
        ];
      } else {
        final applies = nativeApplies;
        final rowIsLearningOnly =
            learningNorm.isNotEmpty && normalizedLanguageCode == learningNorm;
        final showInlineLearningOnlyAudio = rowIsLearningOnly && card.id != 0;
        lemmaBlocks = [
          LanguageLemmaWidget(
            key: ValueKey<String>(
              'dictionary_lemma_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
            ),
            card: card,
            languageCode: languageCode,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            nativeLanguageCodeForScriptSizing:
                context.read<AuthProvider?>()?.currentUser?.langNative,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showOnlyDefaultScript: nativeDefaultScriptOnly,
            showDescription: false,
            showExtraInfo: rowIsLearningOnly
                ? false
                : asymBackLemmaExtraInfo(languageCode),
            showIpa: false,
            showGender: showGender,
            showArticle: showArticle,
            centeredLayout: true,
            mutedTitle: forceMutedTitle,
            wordTitleScale: explanationWordTitleScale,
            showGrammarTags: false,
            showAudio: showInlineLearningOnlyAudio,
            inlineLemmaAudioAfterTitle: showInlineLearningOnlyAudio,
            lemmaAudioAutoPlay: false,
            onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
                ? null
                : (url) => widget.onLemmaAudioUrlUpdated!(card.id, url),
            showTitle: true,
            showTitleMetadataRow: true,
            titlePrimaryOverride: evalPrimary(applies),
            titlePrimaryColor: evalPrimaryColor(applies),
            titleSecondaryOverride: evalSecondary(applies),
            titleSecondaryColor: evalSecondaryColor(applies),
            forceSecondaryOnNewLine: evalStacked(applies),
            forceSecondaryInline: evalForceSecondaryInline(applies),
            suppressCardScriptTexts: applies,
            topLineOverride: card.entryKind?.trim().toLowerCase() == 'word'
                ? null
                : evalTopLine(applies),
            topLineColor: evalTopLineColor(applies),
            initialExpandedGrammarItems:
                _grammarExpandedByFaceKey[grammarStateKey],
            onGrammarExpandedItemsChanged: includeTutorialWrappers
                ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
                : null,
          ),
        ];
      }

      final explanationPhraseTopSpacing = widget.showImage ? 8.0 : 6.0;
      final explanationPhraseBottomSpacing = widget.showImage ? 8.0 : 12.0;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: explanationPhraseTopSpacing),
          ...lemmaBlocks,
          SizedBox(height: explanationPhraseBottomSpacing),
          _hubLearningLemmaGrammarSection(context),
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

    if (presentationMode == DictionaryFacePresentationMode.reproduction) {
      final appliesEvaluationRepro = langMatchesEval(normalizedLanguageCode);
      final evaluationPrimaryTextRepro = evalPrimary(appliesEvaluationRepro);
      final evaluationPrimaryColorRepro =
          evalPrimaryColor(appliesEvaluationRepro);
      final evaluationSecondaryTextRepro =
          evalSecondary(appliesEvaluationRepro);
      final evaluationSecondaryColorRepro =
          evalSecondaryColor(appliesEvaluationRepro);
      final evaluationStackedRepro = evalStacked(appliesEvaluationRepro);
      final showNativeDefinitionForWord =
          card.entryKind?.trim().toLowerCase() == 'word';
      final showDescriptionOnReproduction =
          widget.reproductionShowDescriptionForAllEntries ||
              showNativeDefinitionForWord;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageLemmaWidget(
            key: ValueKey<String>(
              'dictionary_lemma_repro_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
            ),
            card: card,
            languageCode: languageCode,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            nativeLanguageCodeForScriptSizing:
                context.read<AuthProvider?>()?.currentUser?.langNative,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showOnlyDefaultScript: nativeDefaultScriptOnly,
            showDescription: showDescriptionOnReproduction,
            showExampleSentence: false,
            showExtraInfo: false,
            showIpa: false,
            showGender: showGender,
            showArticle: showArticle,
            centeredLayout: true,
            mutedTitle: forceMutedTitle,
            showGrammarTags: false,
            showAudio: false,
            lemmaAudioAutoPlay: false,
            showTitle: true,
            showTitleMetadataRow: true,
            descriptionTopSpacing: 6,
            titlePrimaryOverride: evaluationPrimaryTextRepro,
            titlePrimaryColor: evaluationPrimaryColorRepro,
            titleSecondaryOverride: evaluationSecondaryTextRepro,
            titleSecondaryColor: evaluationSecondaryColorRepro,
            forceSecondaryOnNewLine: evaluationStackedRepro,
            forceSecondaryInline:
                evalForceSecondaryInline(appliesEvaluationRepro),
            suppressCardScriptTexts: appliesEvaluationRepro,
            topLineOverride: evalTopLine(appliesEvaluationRepro),
            topLineColor: evalTopLineColor(appliesEvaluationRepro),
            initialExpandedGrammarItems:
                _grammarExpandedByFaceKey[grammarStateKey],
            onGrammarExpandedItemsChanged: includeTutorialWrappers
                ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
                : null,
          ),
          if (faceIdentity != 'back' && card.grammarTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildGrammarTagsRow(
              context,
              grammarTags: card.grammarTags,
              learningLanguageCode: languageCode,
            ),
          ],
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

    final appliesEvaluation = langMatchesEval(normalizedLanguageCode);
    final evaluationPrimaryText = evalPrimary(appliesEvaluation);
    final evaluationPrimaryColor = evalPrimaryColor(appliesEvaluation);
    final evaluationSecondaryText = evalSecondary(appliesEvaluation);
    final evaluationSecondaryColor = evalSecondaryColor(appliesEvaluation);
    final evaluationStacked = evalStacked(appliesEvaluation);

    final immersionRichLemma =
        presentationMode == DictionaryFacePresentationMode.immersion;
    final showIpaAndAudioOnFace = immersionRichLemma;
    final showInlineImmersionAudio = immersionRichLemma && card.id != 0;
    final showInlineImmersionAudioOnTitle =
        showInlineImmersionAudio && frontLearningTitleOverrideBuilder == null;
    final frontCustomInputDescriptionTopSpacing =
        frontLearningTitleOverrideBuilder == null
            ? 18.0
            : (widget.inputDescriptionTopSpacingOverride != null &&
                    widget.flashcardFacePair == DictionaryFlashcardFacePair.input
                ? widget.inputDescriptionTopSpacingOverride!
                : widget.compactInputDescriptionSpacing &&
                    widget.flashcardFacePair == DictionaryFlashcardFacePair.input
                ? 0.0
                : 18.0);
    final showAudioOnImmersion = showInlineImmersionAudioOnTitle ||
        (showIpaAndAudioOnFace && !widget.showImage);

    final shouldAutoPlayOnThisFace = widget.flashcardFacePair.isTestingStack
        ? faceIdentity == 'back'
        : faceIdentity == 'front';
    final lemmaAudioAutoPlayOnFace = immersionRichLemma &&
        lemmaAudioAutoPlay &&
        includeTutorialWrappers &&
        shouldAutoPlayOnThisFace;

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
          nativeLanguageCodeForScriptSizing:
              context.read<AuthProvider?>()?.currentUser?.langNative,
          enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
          showDescription: widget.showDescription,
          showExampleSentence: widget.showExampleSentence,
          showExtraInfo: widget.showExtraInfo,
          showIpa: showIpaAndAudioOnFace && widget.showIpa,
          showGender: showGender,
          showArticle: showArticle,
          centeredLayout: true,
          mutedTitle: forceMutedTitle,
          showGrammarTags: false,
          showAudio: showAudioOnImmersion,
          inlineLemmaAudioAfterTitle: showInlineImmersionAudioOnTitle,
          lemmaAudioAutoPlay: lemmaAudioAutoPlayOnFace,
          onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
              ? null
              : (url) => widget.onLemmaAudioUrlUpdated!(card.id, url),
          customTitleBuilder: frontLearningTitleOverrideBuilder == null
              ? null
              : (ctx) => frontLearningTitleOverrideBuilder(
                    ctx,
                    card,
                    languageCode,
                  ),
          showTitle: true,
          showTitleMetadataRow: true,
          descriptionTopSpacing: frontCustomInputDescriptionTopSpacing,
          titlePrimaryOverride: evaluationPrimaryText,
          titlePrimaryColor: evaluationPrimaryColor,
          titleSecondaryOverride: evaluationSecondaryText,
          titleSecondaryColor: evaluationSecondaryColor,
          forceSecondaryOnNewLine: evaluationStacked,
          forceSecondaryInline: evalForceSecondaryInline(appliesEvaluation),
          suppressCardScriptTexts: appliesEvaluation,
          topLineOverride: evalTopLine(appliesEvaluation),
          topLineColor: evalTopLineColor(appliesEvaluation),
          initialExpandedGrammarItems:
              _grammarExpandedByFaceKey[grammarStateKey],
          onGrammarExpandedItemsChanged: includeTutorialWrappers
              ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
              : null,
        ),
        if (immersionRichLemma && card.grammarTags.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildGrammarTagsRow(
            context,
            grammarTags: card.grammarTags,
            learningLanguageCode: languageCode,
          ),
        ],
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
}
