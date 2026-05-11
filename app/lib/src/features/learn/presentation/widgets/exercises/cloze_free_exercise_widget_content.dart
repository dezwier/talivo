part of 'cloze_free_exercise_widget.dart';

extension _ClozeFreeExerciseContent on _ClozeFreeExerciseWidgetState {
  Widget _buildClozeFreeExerciseBody(BuildContext context) {
    const contentHorizontalPadding = 32.0;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    const nextButtonHeight = 48.0;
    const nextButtonMargin = 16.0;
    final safeBottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomNextButtonSlotHeight =
        nextButtonHeight + (nextButtonMargin * 2) + safeBottomInset;
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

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

    if (learningLemma == null || _originalPhrase.isEmpty) {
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
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final learningEvForTyping = learningLanguageCode == 'ev';
    final applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );
    final clozePhraseRichBaseStyle =
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .copyWith(
      fontFamily: learningEvForTyping ? 'TengwarAnnatar' : null,
    );
    final clozeTypingStyle = scriptScaledLemmaTextStyle(
      clozePhraseRichBaseStyle,
      scriptName: learningScriptMeta.scriptName,
      scriptCode: learningScriptMeta.scriptCode,
      learningFontSizeFromApi: learningScriptMeta.learningFontSize,
      disableScaling: learningEvForTyping,
      applyDbScriptSizing: applyExerciseSizing,
      learningFontSizingContext: learningFontSizingContext,
    );
    final evalItem =
        PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final entryKind = evalItem
        ?.getCardByLanguage(learningLanguageCode)
        ?.entryKind
        ?.trim()
        .toLowerCase();
    final evaluationLayout = exerciseEvaluationLayoutForEntryKind(entryKind);
    final entryKindForHint = entryKind ??
        entryKindFromLemmaJson(learningLemma)?.trim().toLowerCase();
    final l10n = AppLocalizations.of(context)!;
    final hintLangCode = learningLanguageCode.isNotEmpty
        ? learningLanguageCode
        : (widget.learningLanguage ?? '').toLowerCase();
    Language? hintLanguageMeta;
    for (final lg in languages) {
      if (lg.code.toLowerCase() == hintLangCode) {
        hintLanguageMeta = lg;
        break;
      }
    }
    final resolvedHintLanguageName = hintLanguageMeta != null
        ? getLanguageDisplayName(context, hintLanguageMeta)
        : (hintLangCode.isNotEmpty ? hintLangCode.toUpperCase() : '?');
    final inputHintText = entryKindForHint == 'word'
        ? l10n.learnClozeFreeInputHintWord(resolvedHintLanguageName)
        : l10n.learnClozeFreeInputHintFullSentence(resolvedHintLanguageName);

    final userText = _inputController.text.trim();
    final canSubmit = userText.isNotEmpty || _hintUsed;
    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && canSubmit;
    final showActionButtons = !_hasAnswered && !_waitingForAudio.value;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard =
        evalItem != null && evalLanguages.isNotEmpty;
    final evaluationCardKey =
        ValueKey<String>('cloze_free_eval_${widget.exercise.id}');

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
        useHubScrollableFaces: false,
        prelayoutHiddenSizingFaces: false,
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        evaluationData: DictionaryItemEvaluationData(
          languageCode: learningLanguageCode,
          isSuccess: !_isFailureAttempt,
          isNeutral: _wasSkipped || _hintUsed,
          enteredText: _inputController.text.trim(),
          correctText: _originalPhrase,
          layout: evaluationLayout,
          scriptHint: scriptHint,
        ),
      );
    }

    Widget buildExerciseInputField() {
      final isWordEntry = entryKindForHint == 'word';
      return LayoutBuilder(
        builder: (context, constraints) {
          final hasFlag = learningFlagLanguageCode.isNotEmpty;
          // Keep width accounting in sync with actual flag size (24) + gap (6)
          // to avoid small right-side overflows on narrower layouts.
          const flagWithGap = 30.0;
          const sentenceMaxWidth = 420.0;
          const wordMaxWidth = 200.0;
          final targetMaxWidth = isWordEntry ? wordMaxWidth : sentenceMaxWidth;
          final maxFieldWidth = hasFlag
              ? (constraints.maxWidth - flagWithGap).clamp(120.0, targetMaxWidth)
              : constraints.maxWidth.clamp(120.0, targetMaxWidth);
          return Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (hasFlag)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: LanguageFlagWidget(
                      languageCode: learningFlagLanguageCode,
                      size: 24,
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxFieldWidth),
                  child: TextField(
                    key: _textFieldKey,
                    controller: _inputController,
                    focusNode: _inputFocusNode,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    style: clozeTypingStyle,
                    textAlign: TextAlign.start,
                    scrollPadding: const EdgeInsets.fromLTRB(
                      20,
                      20,
                      20,
                      180,
                    ),
                    onChanged: (_) => _handleExerciseInputChanged(),
                    onSubmitted: (_) {
                      if (showEnterButton) _evaluateAndComplete();
                    },
                    decoration: InputDecoration(
                      hintText: inputHintText,
                      border: const OutlineInputBorder(),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      filled: true,
                      fillColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.5),
                    ),
                    minLines: 1,
                    maxLines: isWordEntry ? 1 : null,
                    textInputAction: TextInputAction.done,
                  ),
                ),
              ],
            ),
          );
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
        useHubScrollableFaces: false,
        prelayoutHiddenSizingFaces: false,
        flashcardFacePair: const DictionaryFlashcardFacePair(
          frontMode: DictionaryFacePresentationMode.immersion,
          backMode: DictionaryFacePresentationMode.reproduction,
        ),
        reproductionShowDescriptionForAllEntries: true,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        frontLearningTitleOverrideBuilder: (_, __, ___) => buildExerciseInputField(),
        dismissKeyboardOnInteraction: true,
      );
    }

    Widget buildFallbackCardShell() {
      Widget face(Widget content) => DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.12),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 1.0,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 1024,
                    cacheHeight: 1024,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image,
                          size: 64,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.3),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: content,
                ),
              ],
            ),
          );

      return TurnableYAxisCard(
        borderRadius: 16,
        outerPadding: EdgeInsets.zero,
        dismissKeyboardOnInteraction: true,
        prelayoutFacesForHeight: false,
        front: face(buildExerciseInputField()),
        back: face(
          Text.rich(
            TextSpan(
              children: textSpansForSingleScriptPhrase(
                learningEvForTyping
                    ? transcribeToTengwar(_originalPhrase)
                    : _originalPhrase,
                clozePhraseRichBaseStyle,
                scriptName: learningScriptMeta.scriptName,
                scriptCode: learningScriptMeta.scriptCode,
                learningFontSizeFromApi: learningScriptMeta.learningFontSize,
                useTengwarFont: learningEvForTyping,
                applyDbScriptSizing: applyExerciseSizing,
                learningFontSizingContext: learningFontSizingContext,
              ),
            ),
            textAlign: TextAlign.center,
            textHeightBehavior: kScriptAwareRichTextHeightBehavior,
          ),
        ),
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _waitingForAudio,
      builder: (context, waitingAudio, scrollChild) {
        final showContinueButton = _hasAnswered && !waitingAudio;
        final showEnterShortcut = !_hasAnswered && !waitingAudio && canSubmit;
        final showEscapeShortcuts = !_hasAnswered && !waitingAudio;

        return Shortcuts(
          shortcuts: {
            if (showEnterShortcut || showContinueButton)
              const SingleActivator(LogicalKeyboardKey.enter):
                  _ClozeFreeNextButtonIntent(),
            if (showEscapeShortcuts)
              const SingleActivator(LogicalKeyboardKey.escape):
                  _ClozeFreeSkipButtonIntent(),
          },
          child: Actions(
            actions: {
              _ClozeFreeNextButtonIntent:
                  CallbackAction<_ClozeFreeNextButtonIntent>(
                onInvoke: (_) {
                  if (_hasAnswered && !waitingAudio) {
                    _handleSecondNext();
                  } else {
                    _evaluateAndComplete();
                  }
                  return null;
                },
              ),
              _ClozeFreeSkipButtonIntent:
                  CallbackAction<_ClozeFreeSkipButtonIntent>(
                onInvoke: (_) {
                  _handleSkip();
                  return null;
                },
              ),
              _ClozeFreeHintButtonIntent:
                  CallbackAction<_ClozeFreeHintButtonIntent>(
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
                if (learningLemmaId != null && _hasAnswered && waitingAudio)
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
                        if (mounted && _hasAnswered && _waitingForAudio.value) {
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
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: contentHorizontalPadding / 2,
                  ),
                  child: canRenderEvaluationCard
                      ? buildExerciseCard()
                      : buildFallbackCardShell(),
                ),
                if (showActionButtons)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26.0),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _handleSkip,
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHigh,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onSurfaceVariant,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 14,
                              ),
                              minimumSize: const Size(0, 48),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.flag_outlined),
                            label: const Text('Skip'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _handleHint,
                            style: FilledButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHigh,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onSurfaceVariant,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 14,
                              ),
                              minimumSize: const Size(0, 48),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.lightbulb_outline),
                            label: const Text('Hint'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                showEnterButton ? _evaluateAndComplete : null,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 14,
                              ),
                              minimumSize: const Size(0, 48),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.keyboard_return),
                            label: const Text('Enter'),
                          ),
                        ),
                      ],
                    ),
                  ),
                SizedBox(
                  height: 10 + keyboardInset,
                ),
              ] else ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: canRenderEvaluationCard
                      ? buildEvaluationCard()
                      : Text.rich(
                          TextSpan(
                            children: textSpansForSingleScriptPhrase(
                              learningEvForTyping
                                  ? transcribeToTengwar(_originalPhrase)
                                  : _originalPhrase,
                              clozePhraseRichBaseStyle,
                              scriptName: learningScriptMeta.scriptName,
                              scriptCode: learningScriptMeta.scriptCode,
                              learningFontSizeFromApi:
                                  learningScriptMeta.learningFontSize,
                              useTengwarFont: learningEvForTyping,
                              applyDbScriptSizing: applyExerciseSizing,
                              learningFontSizingContext:
                                  learningFontSizingContext,
                            ),
                          ),
                          textAlign: TextAlign.center,
                          textHeightBehavior:
                              kScriptAwareRichTextHeightBehavior,
                        ),
                ),
                if (_hasRedLetters)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Mark as correct'),
                          Checkbox(
                            value: _markAsCorrectOverride,
                            visualDensity: VisualDensity.compact,
                            onChanged: (value) =>
                                _setMarkAsCorrectOverride(value ?? false),
                          ),
                        ],
                      ),
                    ),
                  ),
                SizedBox(
                  height: showEvaluationOnly ? bottomNextButtonSlotHeight : 24,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
