part of 'close_exercise_widget.dart';

extension _CloseExerciseContent on _CloseExerciseWidgetState {
  Widget _buildCloseExerciseBody(BuildContext context) {
    const contentHorizontalPadding = 32.0;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    if (keyboardInset > 0 &&
        _inputFocusNode != null &&
        _inputFocusNode!.hasFocus &&
        !_hasAnswered) {
      _scrollToBottomForKeyboard();
    }
    const nextButtonHeight = 48.0;
    const nextButtonMargin = 16.0;
    final safeBottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomNextButtonSlotHeight =
        nextButtonHeight + (nextButtonMargin * 2) + safeBottomInset;

    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

    if (imageUrl == null || imageUrl.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No image available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    if (learningLemma == null || _originalPhrase.isEmpty || _allWords.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No phrase available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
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
    final scriptHint = _buildScriptHint(learningLemma);
    final scriptLabel = scriptHint?.replaceFirst(
        RegExp(r'^Script:\s*', caseSensitive: false), '');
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
    final applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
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
    ).copyWith(fontFamily: closeLearningEv ? 'TengwarAnnatar' : null);
    final closeRevealedPhraseRichBaseStyle =
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .copyWith(
      fontFamily: closeLearningEv ? 'TengwarAnnatar' : null,
    );
    final applyTranslationScriptSizing =
        applyExerciseSizing && nativeTranslation.isEmpty;
    final evalItem =
        PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final entryKind = evalItem
        ?.getCardByLanguage(learningLanguageCode)
        ?.entryKind
        ?.trim()
        .toLowerCase();
    final evaluationLayout = exerciseEvaluationLayoutForEntryKind(entryKind);

    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && _areAllWordsFilled();
    final showActionButtons = !_hasAnswered && !_waitingForAudio.value;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard =
        evalItem != null && evalLanguages.isNotEmpty;
    final evaluationCardKey =
        ValueKey<String>('cloze_eval_${widget.exercise.id}');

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
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        evaluationData: DictionaryItemEvaluationData(
          languageCode: learningLanguageCode,
          isSuccess: !_isFailureAttempt,
          isNeutral: _wasSkipped || _hintUsed,
          enteredText: _userPhrase,
          correctText: _originalPhrase,
          layout: evaluationLayout,
          scriptHint: scriptHint,
        ),
      );
    }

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

    DictionaryItemWidget buildExerciseCard() {
      return DictionaryItemWidget(
        item: evalItem!,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: _languageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showConceptInfo: false,
        showDescription: true,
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
        flashcardFacePair: const DictionaryFlashcardFacePair(
          frontMode: DictionaryFacePresentationMode.immersion,
          backMode: DictionaryFacePresentationMode.reproduction,
        ),
        reproductionShowDescriptionForAllEntries: true,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        frontLearningTitleOverrideBuilder: (_, __, ___) => buildExerciseInput(),
        dismissKeyboardOnInteraction: true,
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _waitingForAudio,
      builder: (context, waitingAudio, scrollChild) {
        final showContinueButton = _hasAnswered && !waitingAudio;
        final showEnterShortcut =
            !_hasAnswered && !waitingAudio && _areAllWordsFilled();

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
              children: [
                scrollChild!,
                if (showEvaluationOnly)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: nextButtonHeight,
                        child: Opacity(
                          opacity: showContinueButton ? 1 : 0,
                          child: IgnorePointer(
                            ignoring: !showContinueButton,
                            child: ExerciseNextButton(
                              onPressed: _handleSecondNext,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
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
      child: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!showEvaluationOnly) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: contentHorizontalPadding / 2,
                  ),
                  child: canRenderEvaluationCard
                      ? buildExerciseCard()
                      : _CloseExerciseFallbackTurnableCard(
                          imageUrl: imageUrl,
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
                                learningFontSizingContext:
                                    learningFontSizingContext,
                              ),
                            ),
                            textAlign: TextAlign.center,
                            textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                          ),
                        ),
                ),
                if (showActionButtons)
                  _CloseExerciseActionButtonsRow(
                    showEnterButton: showEnterButton,
                    onSkip: _handleSkip,
                    onHint: _handleHint,
                    onEnter: () {
                      _evaluateAllWords();
                      _handleComplete();
                    },
                  ),
                SizedBox(
                  height: 10 + keyboardInset,
                ),
              ] else ...[
                _CloseExerciseEvaluationOverlay(
                  bottomNextButtonSlotHeight: bottomNextButtonSlotHeight,
                  showEvaluationOnly: showEvaluationOnly,
                  canRenderEvaluationCard: canRenderEvaluationCard,
                  buildEvaluationCard: buildEvaluationCard,
                  closeLearningEv: closeLearningEv,
                  originalPhrase: _originalPhrase,
                  closeRevealedPhraseRichBaseStyle:
                      closeRevealedPhraseRichBaseStyle,
                  learningScriptMeta: learningScriptMeta,
                  applyExerciseSizing: applyExerciseSizing,
                  learningFontSizingContext: learningFontSizingContext,
                  hasRedLetters: _hasRedLetters,
                  markAsCorrectOverride: _markAsCorrectOverride,
                  onMarkAsCorrectChanged: _setMarkAsCorrectOverride,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
