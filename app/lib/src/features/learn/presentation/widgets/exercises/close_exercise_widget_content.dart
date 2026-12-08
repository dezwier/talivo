part of 'close_exercise_widget.dart';

extension _CloseExerciseContent on _CloseExerciseWidgetState {
  Widget _buildCloseExerciseBody(BuildContext context) {
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = exerciseImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

    final unavailable = typedExerciseUnavailable(
      context,
      imageUrl: imageUrl,
      hasPhrase: learningLemma != null &&
          originalPhrase.isNotEmpty &&
          _allWords.isNotEmpty,
      onSkip: widget.onComplete,
    );
    if (unavailable != null) return unavailable;

    final lemma = TypedExerciseLemma(context, widget, learningLemma!);
    final scriptLabel = lemma.scriptLabel;
    final nativeTranslation =
        (nativeLemma?['translation'] as String? ?? '').trim();
    final translationWithScript = nativeTranslation.isEmpty
        ? (scriptLabel == null || scriptLabel.isEmpty ? '' : '($scriptLabel)')
        : (scriptLabel == null || scriptLabel.isEmpty
            ? nativeTranslation
            : '$nativeTranslation ($scriptLabel)');
    final translationLineMeta = nativeTranslation.isNotEmpty
        ? scriptMetaFromLemmaJson(nativeLemma)
        : lemma.scriptMeta;
    final translationLineEv = nativeTranslation.isNotEmpty
        ? (nativeLemma?['language_code'] as String? ?? '').toLowerCase() == 'ev'
        : lemma.isEv;
    final translationDisplay = translationLineEv
        ? transcribeToTengwar(translationWithScript)
        : translationWithScript;
    final isWordEntry =
        entryKindFromLemmaJson(learningLemma)?.trim().toLowerCase() == 'word';
    final bodyLarge = Theme.of(context).textTheme.bodyLarge;
    final closeBlankTypingStyle = scriptScaledLemmaTextStyle(
      bodyLarge?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1) ??
          const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
      scriptName: lemma.scriptMeta.scriptName,
      scriptCode: lemma.scriptMeta.scriptCode,
      learningFontSizeFromApi: lemma.scriptMeta.learningFontSize,
      disableScaling: lemma.isEv,
      applyDbScriptSizing: lemma.applyExerciseSizing,
      learningFontSizingContext: lemma.learningFontSizingContext,
    ).copyWith(
      fontFamily: lemma.isEv ? 'TengwarAnnatar' : null,
      fontSize: isWordEntry ? (bodyLarge?.fontSize ?? 16) * 1.12 : null,
    );
    final wordScriptLabel =
        isWordEntry && scriptLabel != null && scriptLabel.isNotEmpty
            ? scriptLabel
            : null;

    _CloseExercisePhraseBlock phraseBlock({required bool editable}) {
      return _CloseExercisePhraseBlock(
        contentHorizontalPadding:
            editable ? 0 : kDictionaryCardHorizontalMargin,
        keyboardInset: 0,
        showTranslationLine: false,
        includeBottomSpacing: false,
        showLearningFlag: true,
        learningFlagLanguageCode: lemma.flagLanguageCode,
        translationDisplay: translationDisplay,
        translationWithScript: translationWithScript,
        translationLineMeta: translationLineMeta,
        translationLineEv: translationLineEv,
        applyTranslationScriptSizing:
            lemma.applyExerciseSizing && nativeTranslation.isEmpty,
        learningFontSizingContext: lemma.learningFontSizingContext,
        allWords: _allWords,
        wordLeadingPunctuation: _wordLeadingPunctuation,
        wordTrailingPunctuation: _wordTrailingPunctuation,
        blankIndices: _blankIndices,
        learningScriptMeta: lemma.scriptMeta,
        applyExerciseSizing: lemma.applyExerciseSizing,
        closeLearningEv: lemma.isEv,
        closeBlankTypingStyle: closeBlankTypingStyle,
        closeRevealedPhraseRichBaseStyle: lemma.phraseRichBaseStyle,
        hasAnswered: hasAnswered,
        waitingForAudio: waitingForAudio.value,
        inputController: editable ? _inputController : null,
        inputFocusNode: editable ? _inputFocusNode : null,
        wordScriptLabel: editable ? wordScriptLabel : null,
        buildColoredWord: _buildColoredWord,
        onTextChange: editable ? _handleTextChange : (_) {},
        onTextSubmitted: (_) {
          if (editable && _areAllWordsFilled() && canInteract) {
            _submitAnswer();
          }
        },
      );
    }

    return TypedExerciseContent(
      host: this,
      lemma: lemma,
      imageUrl: imageUrl!,
      cardKeyPrefix: 'close_card_',
      showDescriptionOnInput: lemma.evalEntryKind == 'word',
      input: phraseBlock(editable: true),
      fallbackEvaluation: phraseBlock(editable: false),
      evaluationInput: _userPhrase,
      evaluationFullWidth: true,
      fallbackFaceContentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      canSubmit: _areAllWordsFilled(),
      onSubmit: () => _submitAnswer(),
      onSkip: _handleSkip,
      onHint: _handleHint,
    );
  }
}
