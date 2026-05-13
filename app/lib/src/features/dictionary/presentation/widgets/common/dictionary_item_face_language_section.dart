part of 'dictionary_item.dart';
extension _DictionaryItemFaceLanguageSection on _DictionaryItemWidgetState {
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

    bool langMatchesEval(String norm) {
      final ev = evaluation;
      return ev != null && ev.languageCode.trim().toLowerCase() == norm;
    }

    String? evalPrimary(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      return e.isNeutral
          ? e.correctText.trim()
          : e.isSuccess
              ? e.correctText.trim()
              : e.layout == DictionaryItemEvaluationLayout.stacked
                  ? e.correctText.trim()
                  : e.enteredText.trim();
    }

    Color? evalPrimaryColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      return e.isNeutral
          ? _DictionaryItemFace._evaluationNeutralColor
          : e.isSuccess
              ? _DictionaryItemFace._evaluationSuccessColor
              : e.layout == DictionaryItemEvaluationLayout.stacked
                  ? _DictionaryItemFace._evaluationSuccessColor
                  : _DictionaryItemFace._evaluationErrorColor;
    }

    String? evalSecondary(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout == DictionaryItemEvaluationLayout.stacked) return null;
      return e.correctText.trim();
    }

    Color? evalSecondaryColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      return _DictionaryItemFace._evaluationSuccessColor;
    }

    bool evalStacked(bool applies) {
      if (!applies || evaluation == null) return false;
      final e = evaluation;
      return !e.isSuccess &&
          !e.isNeutral &&
          e.layout == DictionaryItemEvaluationLayout.stacked;
    }

    String? evalTopLine(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
      return e.enteredText.trim();
    }

    Color? evalTopLineColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
      return _DictionaryItemFace._evaluationErrorColor;
    }

    bool evalForceSecondaryInline(bool applies) {
      if (!applies) return false;
      final ev = evaluation;
      if (ev == null) return false;
      return ev.layout == DictionaryItemEvaluationLayout.sideBySide;
    }

    final grammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: languageCode,
      cardId: card.id,
    );
    final isExplanationFace =
        presentationMode == DictionaryFacePresentationMode.explanation;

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
        final bothWords = card.entryKind?.trim().toLowerCase() == 'word' &&
            lc.entryKind?.trim().toLowerCase() == 'word';

        if (bothWords) {
          final theme = Theme.of(context);
          final titleLarge = theme.textTheme.titleLarge;
          final immersionWordSize = AppTypography.scaleFontSize(
                (titleLarge?.fontSize ?? 22) * 0.95,
              ) *
              explanationWordTitleScale;
          final baseStyle = titleLarge?.copyWith(
                fontSize: immersionWordSize,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                fontFamily: 'tt_ramilas',
              ) ??
              TextStyle(
                fontSize: immersionWordSize,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                fontFamily: 'tt_ramilas',
              );
          final syncedFlagSize =
              (baseStyle.fontSize ?? immersionWordSize).clamp(16.0, 34.0);
          final neutral = theme.colorScheme.onSurface;

          var nativeDisplayText = evalPrimary(nativeApplies) ??
              dictionaryLemmaSentenceCase(
                dictionaryCardPrimaryTitleText(
                  card: card,
                  languageCode: languageCode,
                  suppressScriptTexts: nativeApplies,
                  targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
                  enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
                ),
              );
          var learningDisplayText = evalPrimary(learningApplies) ??
              dictionaryLemmaSentenceCase(
                dictionaryCardPrimaryTitleText(
                  card: lc,
                  languageCode: learningRaw,
                  suppressScriptTexts: learningApplies,
                  targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
                  enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
                ),
              );
          final learningEv = learningRaw.trim().toLowerCase() == 'ev';
          final nativeEv = languageCode.trim().toLowerCase() == 'ev';
          if (nativeEv) {
            nativeDisplayText = transcribeToTengwar(nativeDisplayText);
          }
          if (learningEv) {
            learningDisplayText = transcribeToTengwar(learningDisplayText);
          }
          nativeDisplayText =
              nativeDisplayText.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();
          learningDisplayText =
              learningDisplayText.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();

          final scaleLearningRow = applyLearningScriptDbFontSizingForLemma(
            lemmaLanguageCode: learningRaw,
            sessionLearningLanguageCode: widget.targetLanguageCode,
            entryKind: lc.entryKind,
          );
          final userForScriptSizing =
              context.read<AuthProvider?>()?.currentUser;
          final learningRowFontSizingContext = scaleLearningRow
              ? learningFontSizingContextFromSessionCodes(
                  sessionLearningLanguageCode: widget.targetLanguageCode,
                  sessionNativeLanguageCode: userForScriptSizing?.langNative,
                )
              : null;

          final learningMeta = dictionaryCardPrimaryScriptMeta(
            card: lc,
            languageCode: learningRaw,
            suppressScriptTexts: learningApplies,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
          );
          var learningScriptName = learningMeta.scriptName;
          var learningScriptCode = learningMeta.scriptCode;
          var learningFontSizeFromApi = learningMeta.learningFontSize;
          if (evaluation != null &&
              learningApplies &&
              evaluation.scriptHint != null) {
            final parsed = _parsedScriptLabelFromHint(evaluation.scriptHint);
            if (parsed != null && parsed.isNotEmpty) {
              learningScriptName = parsed;
              learningScriptCode = null;
              learningFontSizeFromApi = null;
            }
          }

          final nativeStyle = baseStyle.copyWith(
            color: evalPrimaryColor(nativeApplies) ?? neutral,
            fontFamily: nativeEv ? 'TengwarAnnatar' : null,
          );
          final learningStyle = baseStyle.copyWith(
            color: evalPrimaryColor(learningApplies) ??
                neutral.withValues(alpha: 0.58),
            fontFamily: learningEv ? 'TengwarAnnatar' : null,
          );

          lemmaBlocks = [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxW = constraints.maxWidth;
                  final row = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.max,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            LanguageFlagWidget(
                              languageCode: learningRaw,
                              size: syncedFlagSize,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: textSpansForSingleScriptPhrase(
                                    learningDisplayText,
                                    learningStyle,
                                    scriptName: learningScriptName,
                                    scriptCode: learningScriptCode,
                                    learningFontSizeFromApi:
                                        learningFontSizeFromApi,
                                    useTengwarFont: learningEv,
                                    applyDbScriptSizing: scaleLearningRow,
                                    learningFontSizingContext:
                                        learningRowFontSizingContext,
                                  ),
                                ),
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '·',
                          style: baseStyle.copyWith(
                            color: neutral.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            LanguageFlagWidget(
                              languageCode: languageCode,
                              size: syncedFlagSize,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: textSpansForSingleScriptPhrase(
                                    nativeDisplayText,
                                    nativeStyle,
                                    useTengwarFont: nativeEv,
                                    applyDbScriptSizing: false,
                                  ),
                                ),
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                                textAlign: TextAlign.start,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW),
                      child: row,
                    ),
                  );
                },
              ),
            ),
          ];
        } else {
          final learnGrammarKey = _faceGrammarStateKey(
            faceIdentity: faceIdentity,
            languageCode: learningRaw,
            cardId: lc.id,
          );
          final showInlineLearningAudio = lc.id != 0;
          lemmaBlocks = [
            LanguageLemmaWidget(
              key: ValueKey<String>(
                'dictionary_lemma_${faceIdentity}_native_${languageCode.toLowerCase()}_${card.id}',
              ),
              card: card,
              languageCode: languageCode,
              targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
              nativeLanguageCodeForScriptSizing:
                  context.read<AuthProvider?>()?.currentUser?.langNative,
              enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
              showDescription: false,
              showExtraInfo: asymBackLemmaExtraInfo(languageCode),
              showIpa: false,
              showGender: showGender,
              showArticle: showArticle,
              centeredLayout: true,
              mutedTitle: forceMutedTitle,
              wordTitleScale: explanationWordTitleScale,
              showGrammarTags: false,
              showAudio: false,
              lemmaAudioAutoPlay: false,
              showTitle: true,
              showTitleMetadataRow: true,
              titlePrimaryOverride: evalPrimary(nativeApplies),
              titlePrimaryColor: evalPrimaryColor(nativeApplies),
              titleSecondaryOverride: evalSecondary(nativeApplies),
              titleSecondaryColor: evalSecondaryColor(nativeApplies),
              forceSecondaryOnNewLine: evalStacked(nativeApplies),
              forceSecondaryInline: evalForceSecondaryInline(nativeApplies),
              suppressCardScriptTexts: nativeApplies,
              topLineOverride: card.entryKind?.trim().toLowerCase() == 'word'
                  ? null
                  : evalTopLine(nativeApplies),
              topLineColor: evalTopLineColor(nativeApplies),
              initialExpandedGrammarItems:
                  _grammarExpandedByFaceKey[grammarStateKey],
              onGrammarExpandedItemsChanged: includeTutorialWrappers
                  ? (items) =>
                      _storeGrammarExpandedItems(grammarStateKey, items)
                  : null,
            ),
            const SizedBox(height: 6),
            LanguageLemmaWidget(
              key: ValueKey<String>(
                'dictionary_lemma_${faceIdentity}_learning_${learningRaw.toLowerCase()}_${lc.id}',
              ),
              card: lc,
              languageCode: learningRaw,
              targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
              nativeLanguageCodeForScriptSizing:
                  context.read<AuthProvider?>()?.currentUser?.langNative,
              enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
              showDescription: false,
              showExtraInfo: false,
              showIpa: false,
              showGender: learnShowGender,
              showArticle: learnShowArticle,
              centeredLayout: true,
              mutedTitle: forceMutedTitle,
              wordTitleScale: explanationWordTitleScale,
              showGrammarTags: false,
              showAudio: showInlineLearningAudio,
              inlineLemmaAudioAfterTitle: showInlineLearningAudio,
              lemmaAudioAutoPlay: false,
              onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
                  ? null
                  : (url) => widget.onLemmaAudioUrlUpdated!(lc.id, url),
              showTitle: true,
              showTitleMetadataRow: true,
              titlePrimaryOverride: evalPrimary(learningApplies),
              titlePrimaryColor:
                  evalPrimaryColor(learningApplies) ?? learningMutedColor,
              titleSecondaryOverride: evalSecondary(learningApplies),
              titleSecondaryColor: evalSecondaryColor(learningApplies),
              forceSecondaryOnNewLine: evalStacked(learningApplies),
              forceSecondaryInline: evalForceSecondaryInline(learningApplies),
              suppressCardScriptTexts: learningApplies,
              topLineOverride: lc.entryKind?.trim().toLowerCase() == 'word'
                  ? null
                  : evalTopLine(learningApplies),
              topLineColor: evalTopLineColor(learningApplies),
              initialExpandedGrammarItems:
                  _grammarExpandedByFaceKey[learnGrammarKey],
              onGrammarExpandedItemsChanged: includeTutorialWrappers
                  ? (items) =>
                      _storeGrammarExpandedItems(learnGrammarKey, items)
                  : null,
            ),
          ];
        }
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
