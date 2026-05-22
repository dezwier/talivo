part of 'close_exercise_widget.dart';

extension _CloseExerciseContent on _CloseExerciseWidgetState {
  Widget _buildCloseExerciseBody(BuildContext context) {
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

    if (imageUrl == null || imageUrl.isEmpty) {
      return buildExerciseUnavailablePlaceholder(
        context,
        icon: Icons.image_not_supported,
        message: 'No image available for this concept',
        onSkip: widget.onComplete,
      );
    }

    if (learningLemma == null || _originalPhrase.isEmpty || _allWords.isEmpty) {
      return buildExerciseUnavailablePlaceholder(
        context,
        icon: Icons.info_outline,
        message: 'No phrase available for this concept',
        onSkip: widget.onComplete,
      );
    }

    final learningLemmaId = learningLemma['id'] as int?;
    final learningAudioPath = learningLemma['audio_path'] as String?;
    final learningTerm = learningLemma['translation'] as String?;
    final learningLanguageCode =
        (learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningFlagLanguageCode = learningLanguageCode.isNotEmpty
        ? learningLanguageCode
        : (widget.learningLanguage ?? '').toLowerCase();
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((lg) => lg.hasGender)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((lg) => lg.hasMultipleArticles)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final scriptLabel = exerciseWordInputScriptLabel(
      learningLemma: learningLemma,
      languageCode: learningLanguageCode,
    );
    final nativeTranslation =
        (nativeLemma?['translation'] as String? ?? '').trim();
    final translationWithScript = nativeTranslation.isEmpty
        ? (scriptLabel == null || scriptLabel.isEmpty ? '' : '($scriptLabel)')
        : (scriptLabel == null || scriptLabel.isEmpty
            ? nativeTranslation
            : '$nativeTranslation ($scriptLabel)');
    final translationLineMeta = nativeTranslation.isNotEmpty
        ? scriptMetaFromLemmaJson(nativeLemma)
        : scriptMetaFromLemmaJson(learningLemma);
    final translationLineEv = nativeTranslation.isNotEmpty
        ? (nativeLemma?['language_code'] as String? ?? '').toLowerCase() == 'ev'
        : learningLanguageCode == 'ev';
    final translationDisplay = translationLineEv
        ? transcribeToTengwar(translationWithScript)
        : translationWithScript;
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final closeLearningEv = learningLanguageCode == 'ev';
    final closeEntryKind = entryKindFromLemmaJson(learningLemma);
    final isWordEntry = closeEntryKind?.trim().toLowerCase() == 'word';
    final applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: closeEntryKind,
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );
    final closeBlankTypingStyle = scriptScaledLemmaTextStyle(
      Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ) ??
          const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
      scriptName: learningScriptMeta.scriptName,
      scriptCode: learningScriptMeta.scriptCode,
      learningFontSizeFromApi: learningScriptMeta.learningFontSize,
      disableScaling: closeLearningEv,
      applyDbScriptSizing: applyExerciseSizing,
      learningFontSizingContext: learningFontSizingContext,
    ).copyWith(
      fontFamily: closeLearningEv ? 'TengwarAnnatar' : null,
      fontSize: isWordEntry
          ? (Theme.of(context).textTheme.bodyLarge?.fontSize ?? 16) * 1.12
          : null,
    );
    final closeRevealedPhraseRichBaseStyle =
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .copyWith(
      fontFamily: closeLearningEv ? 'TengwarAnnatar' : null,
    );
    final applyTranslationScriptSizing =
        applyExerciseSizing && nativeTranslation.isEmpty;
    final evalItem =
        PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final evalLearningCard = evalItem?.getCardByLanguage(learningLanguageCode);
    final isWordEvaluationEntry = evalItem
            ?.getCardByLanguage(learningLanguageCode)
            ?.entryKind
            ?.trim()
            .toLowerCase() ==
        'word';

    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && _areAllWordsFilled();
    final showActionButtons = !_hasAnswered &&
        !_waitingForAudio.value &&
        !_inputCardPhysicalBackFaceVisible;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard =
        evalItem != null && evalLanguages.isNotEmpty;
    final evaluationCardKey =
        ValueKey<String>('cloze_eval_${widget.exercise.id}');

    TextStyle cardEvaluationTitleStyle() {
      final theme = Theme.of(context);
      final titleLarge = theme.textTheme.titleLarge;
      final baseSize =
          AppTypography.scaleFontSize((titleLarge?.fontSize ?? 22) * 0.95);
      final phraseSize = isWordEvaluationEntry ? baseSize * 1.28 : baseSize;
      return titleLarge?.copyWith(
            fontSize: phraseSize,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
            fontFamily: 'tt_ramilas',
          ) ??
          TextStyle(
            fontSize: phraseSize,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
            fontFamily: 'tt_ramilas',
          );
    }

    const successPastelColor = Color(0xFF5F9F74);
    const errorPastelColor = Color(0xFFC26D78);

    List<InlineSpan> buildCardInlineEvaluationSpans(TextStyle baseStyle) {
      final shouldRenderAsSuccess = !_isEffectiveFailureAttempt;
      if (shouldRenderAsSuccess) {
        return [
          TextSpan(
            text: _originalPhrase,
            style: baseStyle.copyWith(color: successPastelColor),
          ),
        ];
      }

      return buildGroupedClozeDiffSpans(
        input: _userPhrase,
        expected: _originalPhrase,
        matchStyle: baseStyle,
        wrongSpanStyle: baseStyle.copyWith(
          color: errorPastelColor,
          decoration: TextDecoration.lineThrough,
          decorationColor: errorPastelColor,
        ),
        correctionSpanStyle: baseStyle.copyWith(
          color: successPastelColor,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    Widget buildCardEvaluationPhrase() {
      final spans = <InlineSpan>[];
      final titleStyle = cardEvaluationTitleStyle();
      final syncedTitleIconSize =
          (titleStyle.fontSize ?? 22).clamp(16.0, 34.0).toDouble();
      if (learningFlagLanguageCode.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Transform.translate(
                offset: const Offset(0, -3),
                child: LanguageFlagWidget(
                  languageCode: learningFlagLanguageCode,
                  size: syncedTitleIconSize,
                ),
              ),
            ),
          ),
        );
      }
      spans.addAll(
        buildCardInlineEvaluationSpans(titleStyle),
      );
      if (evalLearningCard != null && evalLearningCard.id != 0) {
        spans.add(const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(width: 6),
        ));
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: SizedBox(
              width: syncedTitleIconSize,
              height: syncedTitleIconSize,
              child: Center(
                child: Transform.translate(
                  offset: const Offset(0, -2),
                  child: LemmaAudioPlayer(
                    lemmaId: evalLearningCard.id,
                    audioPath: evalLearningCard.audioPath,
                    term: evalLearningCard.translation,
                    description: evalLearningCard.description,
                    languageCode: evalLearningCard.languageCode,
                    iconSize: syncedTitleIconSize,
                    alwaysShowVolumeIcon: true,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Text.rich(
        TextSpan(children: spans),
        textAlign: TextAlign.center,
        textHeightBehavior: kScriptAwareRichTextHeightBehavior,
      );
    }

    DictionaryItemWidget buildEvaluationCard() {
      return DictionaryItemWidget(
        key: evaluationCardKey,
        item: evalItem!,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: _languageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showConceptInfo: false,
        showTopicIconsInCenteredMetadata: true,
        showLongPressActions: false,
        showActionButtons: false,
        editEnabled: false,
        editDisabledMessage: '',
        onEditPressed: () {},
        learnEnabled: false,
        learnDisabledMessage: '',
        onLearnPressed: () {},
        reportEnabled: false,
        reportDisabledMessage: '',
        onReportPressed: () {},
        autoPlayImmersionFaceAudio: false,
        useHubScrollableFaces: true,
        prelayoutHiddenSizingFaces: true,
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        frontLearningTitleOverrideBuilder: (_, __, ___) =>
            buildCardEvaluationPhrase(),
        dismissKeyboardOnInteraction: true,
        cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
      );
    }

    final wordScriptLabel =
        isWordEntry && scriptLabel != null && scriptLabel.isNotEmpty
            ? scriptLabel
            : null;

    Widget buildExerciseInput() {
      return _CloseExercisePhraseBlock(
        contentHorizontalPadding: 0,
        keyboardInset: 0,
        showTranslationLine: false,
        includeBottomSpacing: false,
        showLearningFlag: true,
        learningFlagLanguageCode: learningFlagLanguageCode,
        translationDisplay: translationDisplay,
        translationWithScript: translationWithScript,
        translationLineMeta: translationLineMeta,
        translationLineEv: translationLineEv,
        applyTranslationScriptSizing: applyTranslationScriptSizing,
        learningFontSizingContext: learningFontSizingContext,
        allWords: _allWords,
        wordLeadingPunctuation: _wordLeadingPunctuation,
        wordTrailingPunctuation: _wordTrailingPunctuation,
        blankIndices: _blankIndices,
        learningScriptMeta: learningScriptMeta,
        applyExerciseSizing: applyExerciseSizing,
        closeLearningEv: closeLearningEv,
        closeBlankTypingStyle: closeBlankTypingStyle,
        closeRevealedPhraseRichBaseStyle: closeRevealedPhraseRichBaseStyle,
        hasAnswered: _hasAnswered,
        waitingForAudio: _waitingForAudio.value,
        inputController: _inputController,
        inputFocusNode: _inputFocusNode,
        wordScriptLabel: wordScriptLabel,
        buildColoredWord: _buildColoredWord,
        onTextChange: _handleTextChange,
        onTextSubmitted: (String value) {
          if (_areAllWordsFilled() &&
              !_hasAnswered &&
              !_waitingForAudio.value) {
            _evaluateAllWords();
            _handleComplete();
          }
        },
      );
    }

    Widget buildEvaluatedPhrase() {
      return _CloseExercisePhraseBlock(
        contentHorizontalPadding: kDictionaryCardHorizontalMargin,
        keyboardInset: 0,
        showTranslationLine: false,
        includeBottomSpacing: false,
        showLearningFlag: true,
        learningFlagLanguageCode: learningFlagLanguageCode,
        translationDisplay: translationDisplay,
        translationWithScript: translationWithScript,
        translationLineMeta: translationLineMeta,
        translationLineEv: translationLineEv,
        applyTranslationScriptSizing: applyTranslationScriptSizing,
        learningFontSizingContext: learningFontSizingContext,
        allWords: _allWords,
        wordLeadingPunctuation: _wordLeadingPunctuation,
        wordTrailingPunctuation: _wordTrailingPunctuation,
        blankIndices: _blankIndices,
        learningScriptMeta: learningScriptMeta,
        applyExerciseSizing: applyExerciseSizing,
        closeLearningEv: closeLearningEv,
        closeBlankTypingStyle: closeBlankTypingStyle,
        closeRevealedPhraseRichBaseStyle: closeRevealedPhraseRichBaseStyle,
        hasAnswered: _hasAnswered,
        waitingForAudio: _waitingForAudio.value,
        inputController: null,
        inputFocusNode: null,
        buildColoredWord: _buildColoredWord,
        onTextChange: (_) {},
        onTextSubmitted: (_) {},
      );
    }

    DictionaryItemWidget buildExerciseCard() {
      return DictionaryItemWidget(
        item: evalItem!,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: _languageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showConceptInfo: false,
        showDescription: isWordEvaluationEntry,
        showExampleSentence: false,
        showExtraInfo: false,
        showIpa: false,
        showTopicIconsInCenteredMetadata: true,
        showLongPressActions: false,
        showActionButtons: false,
        editEnabled: false,
        editDisabledMessage: '',
        onEditPressed: () {},
        learnEnabled: false,
        learnDisabledMessage: '',
        onLearnPressed: () {},
        reportEnabled: false,
        reportDisabledMessage: '',
        onReportPressed: () {},
        autoPlayImmersionFaceAudio: false,
        useHubScrollableFaces: true,
        prelayoutHiddenSizingFaces: true,
        flashcardFacePair: DictionaryFlashcardFacePair.input,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        frontLearningTitleOverrideBuilder: (_, __, ___) => buildExerciseInput(),
        compactInputDescriptionSpacing: true,
        dismissKeyboardOnInteraction: true,
        onPhysicalBackFaceVisibleChanged: _onExerciseCardPhysicalBackVisibility,
        cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _waitingForAudio,
      builder: (context, waitingAudio, _) {
        final showContinueButton = _hasAnswered && !waitingAudio;
        final showMarkAsCorrectActions = _hasAnswered && _hasRedLetters;
        final showEnterShortcut = !_hasAnswered &&
            !waitingAudio &&
            _areAllWordsFilled() &&
            !_inputCardPhysicalBackFaceVisible;

        final phaseLayout = ClozeExercisePhaseLayout(
          showEvaluationOnly: showEvaluationOnly,
          inputCardHorizontalPadding: 0,
          inputCard: canRenderEvaluationCard
              ? buildExerciseCard()
              : ClozeFallbackTurnableExerciseCard(
                  imageUrl: imageUrl,
                  conceptId: exerciseConcept['concept_id'] as int?,
                  faceContentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  onPhysicalBackFaceVisibleChanged:
                      _onExerciseCardPhysicalBackVisibility,
                  frontContent: buildExerciseInput(),
                  backContent: Text.rich(
                    TextSpan(
                      children: textSpansForSingleScriptPhrase(
                        closeLearningEv
                            ? transcribeToTengwar(_originalPhrase)
                            : _originalPhrase,
                        closeRevealedPhraseRichBaseStyle,
                        scriptName: learningScriptMeta.scriptName,
                        scriptCode: learningScriptMeta.scriptCode,
                        learningFontSizeFromApi:
                            learningScriptMeta.learningFontSize,
                        useTengwarFont: closeLearningEv,
                        applyDbScriptSizing: applyExerciseSizing,
                        learningFontSizingContext: learningFontSizingContext,
                      ),
                    ),
                    textAlign: TextAlign.center,
                    textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  ),
                ),
          inputActions: showActionButtons
              ? _CloseExerciseActionButtonsRow(
                  showEnterButton: showEnterButton,
                  onSkip: _handleSkip,
                  onHint: _handleHint,
                  onEnter: () {
                    _evaluateAllWords();
                    _handleComplete();
                  },
                )
              : null,
          evaluationCard: canRenderEvaluationCard
              ? buildEvaluationCard()
              : buildEvaluatedPhrase(),
          evaluationActions: showEvaluationOnly
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ExerciseEvaluationBottomActions(
                    showMarkAsCorrect: _hasRedLetters,
                    markAsCorrectVisible: showMarkAsCorrectActions,
                    markAsCorrectInteractive: showMarkAsCorrectActions,
                    nextVisible: showContinueButton,
                    nextInteractive: showContinueButton,
                    markAsCorrectSelected: _markAsCorrectOverride,
                    onMarkAsCorrectPressed: () => _setMarkAsCorrectOverride(
                      !_markAsCorrectOverride,
                    ),
                    onNextPressed: _handleSecondNext,
                  ),
                )
              : null,
        );

        return Shortcuts(
          shortcuts: {
            if (showEnterShortcut || showContinueButton)
              const SingleActivator(LogicalKeyboardKey.enter):
                  const CloseExerciseNextIntent(),
          },
          child: Actions(
            actions: {
              CloseExerciseNextIntent: CallbackAction<CloseExerciseNextIntent>(
                onInvoke: (_) {
                  if (_hasAnswered && !waitingAudio) {
                    _handleSecondNext();
                  } else {
                    _evaluateAllWords();
                    _handleComplete();
                  }
                  return null;
                },
              ),
              CloseExerciseSkipIntent: CallbackAction<CloseExerciseSkipIntent>(
                onInvoke: (_) {
                  _handleSkip();
                  return null;
                },
              ),
              CloseExerciseHintIntent: CallbackAction<CloseExerciseHintIntent>(
                onInvoke: (_) {
                  _handleHint();
                  return null;
                },
              ),
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                phaseLayout,
                if (learningLemmaId != null &&
                    _isComplete &&
                    _hasAnswered &&
                    waitingAudio)
                  Positioned(
                    left: -1000,
                    top: -1000,
                    child: LemmaAudioPlayer(
                      lemmaId: learningLemmaId,
                      audioPath: learningAudioPath,
                      term: learningTerm,
                      languageCode: learningLanguageCode,
                      useTermOverrideWhenGenerating: true,
                      autoPlay: true,
                      onAudioUrlUpdated: widget.onLemmaAudioBackfilled == null
                          ? null
                          : (String url) {
                              unawaited(
                                widget.onLemmaAudioBackfilled!(
                                  lemmaId: learningLemmaId,
                                  audioPath: url,
                                ),
                              );
                            },
                      onPlaybackComplete: () {
                        if (mounted && _isComplete && _waitingForAudio.value) {
                          _waitingForAudio.value = false;
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
