part of 'dictionary_item.dart';

/// Inline vs stacked native + learning titles on the explanation back face.
extension _DictionaryItemFaceExplanationBilingual on _DictionaryItemWidgetState {
  static const double _kExplanationInlineHorizontalPadding = 4;
  static const double _kExplanationInlineFlagGap = 6;
  static const double _kExplanationInlineSeparatorPadding = 8;

  bool _explanationInlineSpanFitsWidth(
    BuildContext context, {
    required List<InlineSpan> spans,
    required double maxTextWidth,
  }) {
    if (maxTextWidth <= 0) return false;
    if (spans.isEmpty) return true;

    final painter = TextPainter(
      text: TextSpan(children: spans),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();

    return painter.width <= maxTextWidth;
  }

  bool _explanationBilingualTitlesFitOnOneLine(
    BuildContext context, {
    required double maxWidth,
    required TextStyle separatorStyle,
    required List<InlineSpan> learningSpans,
    required List<InlineSpan> nativeSpans,
    required double flagSize,
  }) {
    if (maxWidth <= 0) return false;

    final contentWidth =
        maxWidth - _kExplanationInlineHorizontalPadding * 2;
    if (contentWidth <= 0) return false;

    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);

    final separatorPainter = TextPainter(
      text: TextSpan(text: '·', style: separatorStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    final separatorWidth = separatorPainter.width +
        _kExplanationInlineSeparatorPadding * 2;

    final sideWidth = (contentWidth - separatorWidth) / 2;
    final textMaxWidth = sideWidth - flagSize - _kExplanationInlineFlagGap;
    if (textMaxWidth <= 0) return false;

    return _explanationInlineSpanFitsWidth(
          context,
          spans: learningSpans,
          maxTextWidth: textMaxWidth,
        ) &&
        _explanationInlineSpanFitsWidth(
          context,
          spans: nativeSpans,
          maxTextWidth: textMaxWidth,
        );
  }

  Widget _buildExplanationBilingualInlineRow({
    required BuildContext context,
    required String learningRaw,
    required String languageCode,
    required String nativeDisplayText,
    required String learningDisplayText,
    required TextStyle baseStyle,
    required TextStyle nativeStyle,
    required TextStyle learningStyle,
    required double syncedFlagSize,
    required Color neutral,
    required bool learningEv,
    required bool nativeEv,
    required bool scaleLearningRow,
    required LearningFontSizingContext? learningRowFontSizingContext,
    required String? learningScriptName,
    required String? learningScriptCode,
    required double? learningFontSizeFromApi,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _kExplanationInlineHorizontalPadding,
      ),
      child: Row(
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
                const SizedBox(width: _kExplanationInlineFlagGap),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: textSpansForSingleScriptPhrase(
                        learningDisplayText,
                        learningStyle,
                        scriptName: learningScriptName,
                        scriptCode: learningScriptCode,
                        learningFontSizeFromApi: learningFontSizeFromApi,
                        useTengwarFont: learningEv,
                        applyDbScriptSizing: scaleLearningRow,
                        learningFontSizingContext: learningRowFontSizingContext,
                      ),
                    ),
                    textHeightBehavior: kScriptAwareRichTextHeightBehavior,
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
            padding: const EdgeInsets.symmetric(
              horizontal: _kExplanationInlineSeparatorPadding,
            ),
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
                const SizedBox(width: _kExplanationInlineFlagGap),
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
                    textHeightBehavior: kScriptAwareRichTextHeightBehavior,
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
      ),
    );
  }

  List<Widget> _buildExplanationBilingualStackedLemmas({
    required BuildContext context,
    required DictionaryCard card,
    required DictionaryCard learningCard,
    required String languageCode,
    required String learningRaw,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required bool forceMutedTitle,
    required double explanationWordTitleScale,
    required bool nativeDefaultScriptOnly,
    required bool showGender,
    required bool showArticle,
    required bool learnShowGender,
    required bool learnShowArticle,
    required String grammarStateKey,
    required String learnGrammarStateKey,
    required bool asymBackLemmaExtraInfoNative,
    required DictionaryItemEvaluationData? evaluation,
    required bool Function(String) langMatchesEval,
    required String? Function(bool) evalPrimary,
    required Color? Function(bool) evalPrimaryColor,
    required String? Function(bool) evalSecondary,
    required Color? Function(bool) evalSecondaryColor,
    required bool Function(bool) evalStacked,
    required String? Function(bool) evalTopLine,
    required Color? Function(bool) evalTopLineColor,
    required bool Function(bool) evalForceSecondaryInline,
    required Color? learningMutedColor,
  }) {
    final learningNorm = learningRaw.toLowerCase();
    final nativeNorm = languageCode.trim().toLowerCase();
    final nativeApplies = langMatchesEval(nativeNorm);
    final learningApplies = langMatchesEval(learningNorm);
    final showInlineLearningAudio = learningCard.id != 0;

    return [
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
        showOnlyDefaultScript: nativeDefaultScriptOnly,
        showDescription: false,
        showExtraInfo: asymBackLemmaExtraInfoNative,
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
        initialExpandedGrammarItems: _grammarExpandedByFaceKey[grammarStateKey],
        onGrammarExpandedItemsChanged: includeTutorialWrappers
            ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
            : null,
      ),
      const SizedBox(height: 6),
      LanguageLemmaWidget(
        key: ValueKey<String>(
          'dictionary_lemma_${faceIdentity}_learning_${learningNorm}_${learningCard.id}',
        ),
        card: learningCard,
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
            : (url) => widget.onLemmaAudioUrlUpdated!(learningCard.id, url),
        showTitle: true,
        showTitleMetadataRow: true,
        titlePrimaryOverride: evalPrimary(learningApplies),
        titlePrimaryColor: evalPrimaryColor(learningApplies) ?? learningMutedColor,
        titleSecondaryOverride: evalSecondary(learningApplies),
        titleSecondaryColor: evalSecondaryColor(learningApplies),
        forceSecondaryOnNewLine: evalStacked(learningApplies),
        forceSecondaryInline: evalForceSecondaryInline(learningApplies),
        suppressCardScriptTexts: learningApplies,
        topLineOverride: learningCard.entryKind?.trim().toLowerCase() == 'word'
            ? null
            : evalTopLine(learningApplies),
        topLineColor: evalTopLineColor(learningApplies),
        initialExpandedGrammarItems:
            _grammarExpandedByFaceKey[learnGrammarStateKey],
        onGrammarExpandedItemsChanged: includeTutorialWrappers
            ? (items) =>
                _storeGrammarExpandedItems(learnGrammarStateKey, items)
            : null,
      ),
    ];
  }

  Widget _buildExplanationBilingualLemmaBlock({
    required BuildContext context,
    required DictionaryCard card,
    required DictionaryCard learningCard,
    required String languageCode,
    required String learningRaw,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required bool forceMutedTitle,
    required double explanationWordTitleScale,
    required bool nativeDefaultScriptOnly,
    required bool showGender,
    required bool showArticle,
    required bool learnShowGender,
    required bool learnShowArticle,
    required String grammarStateKey,
    required bool asymBackLemmaExtraInfoNative,
    required DictionaryItemEvaluationData? evaluation,
    required bool nativeApplies,
    required bool learningApplies,
    required Color learningMutedColor,
    required String? Function(bool) evalPrimary,
    required Color? Function(bool) evalPrimaryColor,
    required String? Function(bool) evalSecondary,
    required Color? Function(bool) evalSecondaryColor,
    required bool Function(bool) evalStacked,
    required String? Function(bool) evalTopLine,
    required Color? Function(bool) evalTopLineColor,
    required bool Function(bool) evalForceSecondaryInline,
    required bool Function(String) langMatchesEval,
  }) {
    final theme = Theme.of(context);
    final titleLarge = theme.textTheme.titleLarge;
    final titleSize = AppTypography.scaleFontSize(
          (titleLarge?.fontSize ?? 22) * 0.95,
        ) *
        explanationWordTitleScale;
    final baseStyle = titleLarge?.copyWith(
          fontSize: titleSize,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        ) ??
        TextStyle(
          fontSize: titleSize,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        );
    final syncedFlagSize = (baseStyle.fontSize ?? titleSize).clamp(16.0, 34.0);
    final neutral = theme.colorScheme.onSurface;

    var nativeDisplayText = evalPrimary(nativeApplies) ??
        dictionaryLemmaSentenceCase(
          dictionaryCardPrimaryTitleText(
            card: card,
            languageCode: languageCode,
            suppressScriptTexts: nativeApplies,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showOnlyDefaultScript: nativeDefaultScriptOnly,
          ),
        );
    var learningDisplayText = evalPrimary(learningApplies) ??
        dictionaryLemmaSentenceCase(
          dictionaryCardPrimaryTitleText(
            card: learningCard,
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
      entryKind: learningCard.entryKind,
    );
    final userForScriptSizing = context.read<AuthProvider?>()?.currentUser;
    final learningRowFontSizingContext = scaleLearningRow
        ? learningFontSizingContextFromSessionCodes(
            sessionLearningLanguageCode: widget.targetLanguageCode,
            sessionNativeLanguageCode: userForScriptSizing?.langNative,
          )
        : null;

    final learningMeta = dictionaryCardPrimaryScriptMeta(
      card: learningCard,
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
      color: evalPrimaryColor(learningApplies) ?? neutral.withValues(alpha: 0.58),
      fontFamily: learningEv ? 'TengwarAnnatar' : null,
    );

    final learnGrammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: learningRaw,
      cardId: learningCard.id,
    );

    final learningSpans = textSpansForSingleScriptPhrase(
      learningDisplayText,
      learningStyle,
      scriptName: learningScriptName,
      scriptCode: learningScriptCode,
      learningFontSizeFromApi: learningFontSizeFromApi,
      useTengwarFont: learningEv,
      applyDbScriptSizing: scaleLearningRow,
      learningFontSizingContext: learningRowFontSizingContext,
    );
    final nativeSpans = textSpansForSingleScriptPhrase(
      nativeDisplayText,
      nativeStyle,
      useTengwarFont: nativeEv,
      applyDbScriptSizing: false,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final fitsInline = _explanationBilingualTitlesFitOnOneLine(
          context,
          maxWidth: maxW,
          separatorStyle: baseStyle.copyWith(
            color: neutral.withValues(alpha: 0.55),
          ),
          learningSpans: learningSpans,
          nativeSpans: nativeSpans,
          flagSize: syncedFlagSize,
        );
        final fitsComfortably = maxW > 12 &&
            _explanationBilingualTitlesFitOnOneLine(
              context,
              maxWidth: maxW - 12,
              separatorStyle: baseStyle.copyWith(
                color: neutral.withValues(alpha: 0.55),
              ),
              learningSpans: learningSpans,
              nativeSpans: nativeSpans,
              flagSize: syncedFlagSize,
            );
        if (_explanationBilingualInlineLatched) {
          if (!fitsInline) {
            _explanationBilingualInlineLatched = false;
          }
        } else if (fitsComfortably) {
          _explanationBilingualInlineLatched = true;
        }

        if (_explanationBilingualInlineLatched) {
          return _buildExplanationBilingualInlineRow(
            context: context,
            learningRaw: learningRaw,
            languageCode: languageCode,
            nativeDisplayText: nativeDisplayText,
            learningDisplayText: learningDisplayText,
            baseStyle: baseStyle,
            nativeStyle: nativeStyle,
            learningStyle: learningStyle,
            syncedFlagSize: syncedFlagSize,
            neutral: neutral,
            learningEv: learningEv,
            nativeEv: nativeEv,
            scaleLearningRow: scaleLearningRow,
            learningRowFontSizingContext: learningRowFontSizingContext,
            learningScriptName: learningScriptName,
            learningScriptCode: learningScriptCode,
            learningFontSizeFromApi: learningFontSizeFromApi,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _buildExplanationBilingualStackedLemmas(
            context: context,
            card: card,
            learningCard: learningCard,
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
            learnGrammarStateKey: learnGrammarStateKey,
            asymBackLemmaExtraInfoNative: asymBackLemmaExtraInfoNative,
            evaluation: evaluation,
            langMatchesEval: langMatchesEval,
            evalPrimary: evalPrimary,
            evalPrimaryColor: evalPrimaryColor,
            evalSecondary: evalSecondary,
            evalSecondaryColor: evalSecondaryColor,
            evalStacked: evalStacked,
            evalTopLine: evalTopLine,
            evalTopLineColor: evalTopLineColor,
            evalForceSecondaryInline: evalForceSecondaryInline,
            learningMutedColor: learningMutedColor,
          ),
        );
      },
    );
  }
}
