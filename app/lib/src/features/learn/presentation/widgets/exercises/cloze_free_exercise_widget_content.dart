part of 'cloze_free_exercise_widget.dart';

extension _ClozeFreeExerciseContent on _ClozeFreeExerciseWidgetState {
  Widget _buildClozeFreeExerciseBody(BuildContext context) {
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    if (imageUrl == null || imageUrl.isEmpty) {
      return buildExerciseUnavailablePlaceholder(
        context,
        icon: Icons.image_not_supported,
        message: 'No image available for this concept',
        onSkip: widget.onComplete,
      );
    }

    if (learningLemma == null || _originalPhrase.isEmpty) {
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
    final evalLearningCard = evalItem?.getCardByLanguage(learningLanguageCode);
    final entryKind = evalItem
        ?.getCardByLanguage(learningLanguageCode)
        ?.entryKind
        ?.trim()
        .toLowerCase();
    final isWordEvaluationEntry = entryKind == 'word';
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
    final scriptLabel = exerciseWordInputScriptLabel(
      learningLemma: learningLemma,
      languageCode: learningLanguageCode,
    );
    final isWordEntry = entryKindForHint == 'word';
    final showWordScriptLabel = isWordEntry && scriptLabel != null;
    final inputHintText = isWordEntry
        ? (showWordScriptLabel ? scriptLabel : null)
        : scriptLabel != null
            ? l10n.learnClozeFreeInputHintScript(scriptLabel)
            : l10n
                .learnClozeFreeInputHintFullSentence(resolvedHintLanguageName);

    final userText = _inputController.text.trim();
    final canSubmit = userText.isNotEmpty || _hintUsed;
    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && canSubmit;
    final showActionButtons = !_hasAnswered &&
        !_waitingForAudio.value &&
        !_inputCardPhysicalBackFaceVisible;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages = evalItem == null
        ? const <String>[]
        : lessonExerciseLanguagesToShow(
            evalItem,
            nativeLanguage: widget.nativeLanguage,
            learningLanguage: widget.learningLanguage,
          );
    final useDictionaryLessonCard =
        evalItem != null && evalLanguages.length >= 2;
    final lessonCardKey =
        ValueKey<String>('cloze_free_card_${widget.exercise.id}');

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
        input: _inputController.text.trim(),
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
      spans.addAll(buildCardInlineEvaluationSpans(titleStyle));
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

    List<InlineSpan> buildInlineEvaluationSpans(TextStyle baseStyle) {
      if (!_hasRedLetters) {
        return [TextSpan(text: _originalPhrase, style: baseStyle)];
      }

      return buildGroupedClozeDiffSpans(
        input: _inputController.text.trim(),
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

    Widget buildEvaluationPhrase() {
      final spans = <InlineSpan>[];
      if (learningFlagLanguageCode.isNotEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: LanguageFlagWidget(
                languageCode: learningFlagLanguageCode,
                size: 24,
              ),
            ),
          ),
        );
      }
      spans.addAll(buildInlineEvaluationSpans(clozeTypingStyle));
      return SizedBox(
        width: double.infinity,
        child: Text.rich(
          TextSpan(children: spans),
          textAlign: TextAlign.center,
          textHeightBehavior: kScriptAwareRichTextHeightBehavior,
        ),
      );
    }

    Widget buildExerciseInputField() {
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
              ? (constraints.maxWidth - flagWithGap)
                  .clamp(120.0, targetMaxWidth)
              : constraints.maxWidth.clamp(120.0, targetMaxWidth);
          final wordScriptHintStyle = showWordScriptLabel
              ? exerciseInlineScriptLabelStyle(context)
              : null;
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
                    controller: _inputController,
                    focusNode: _inputFocusNode,
                    autofocus: false,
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
                      hintStyle: wordScriptHintStyle,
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

    DictionaryItemWidget buildLessonCard() {
      return DictionaryItemWidget(
        key: lessonCardKey,
        item: evalItem!,
        sourceLanguageCode: widget.nativeLanguage,
        targetLanguageCode: widget.learningLanguage,
        languageVisibility: _languageVisibility(evalLanguages),
        languagesToShow: evalLanguages,
        allItems: [evalItem],
        showConceptInfo: false,
        showDescription: showEvaluationOnly || isWordEntry,
        showExampleSentence: showEvaluationOnly,
        showExtraInfo: showEvaluationOnly,
        showIpa: showEvaluationOnly,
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
        flashcardFacePair: showEvaluationOnly
            ? DictionaryFlashcardFacePair.learning
            : DictionaryFlashcardFacePair.input,
        freezeHubDisplayHeight: showEvaluationOnly,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        frontLearningTitleOverrideBuilder: (_, __, ___) =>
            LessonCardPhraseCrossfade(
          showEvaluation: showEvaluationOnly,
          inputChild: buildExerciseInputField(),
          evaluationChild: buildCardEvaluationPhrase(),
        ),
        inputDescriptionTopSpacingOverride: showEvaluationOnly ? null : 6.0,
        compactInputDescriptionSpacing: !showEvaluationOnly,
        dismissKeyboardOnInteraction: true,
        onPhysicalBackFaceVisibleChanged:
            showEvaluationOnly ? null : _onExerciseCardPhysicalBackVisibility,
        cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
      );
    }

    final Widget lessonCard = useDictionaryLessonCard
        ? buildLessonCard()
        : ClozeFallbackTurnableExerciseCard(
            imageUrl: imageUrl,
            conceptId: exerciseConcept['concept_id'] as int?,
            onPhysicalBackFaceVisibleChanged:
                _onExerciseCardPhysicalBackVisibility,
            frontContent: LessonCardPhraseCrossfade(
              showEvaluation: showEvaluationOnly,
              inputChild: buildExerciseInputField(),
              evaluationChild: buildEvaluationPhrase(),
            ),
            backContent: Text.rich(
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
          );

    final colorScheme = Theme.of(context).colorScheme;
    final skipIconColor = colorScheme.secondary.withValues(alpha: 0.82);
    const hintIconColor = Color(0xFFAE8E2D);

    Widget? bottomActions;
    if (showEvaluationOnly) {
      bottomActions = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ValueListenableBuilder<bool>(
          valueListenable: _waitingForAudio,
          builder: (context, waitingAudio, _) {
            return ExerciseEvaluationBottomActions(
              showMarkAsCorrect: _hasRedLetters,
              markAsCorrectVisible: _hasAnswered && _hasRedLetters,
              markAsCorrectInteractive: _hasAnswered && _hasRedLetters,
              nextVisible: _hasAnswered && !waitingAudio,
              nextInteractive: _hasAnswered && !waitingAudio,
              markAsCorrectSelected: _markAsCorrectOverride,
              onMarkAsCorrectPressed: () => _setMarkAsCorrectOverride(
                !_markAsCorrectOverride,
              ),
              onNextPressed: _handleSecondNext,
            );
          },
        ),
      );
    } else if (showActionButtons) {
      bottomActions = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kDictionaryCardHorizontalMargin,
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _handleSkip,
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHigh,
                  foregroundColor: colorScheme.onSurfaceVariant,
                  iconColor: skipIconColor,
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
                icon: const Icon(Icons.skip_next),
                label: const Text('Skip'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _handleHint,
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHigh,
                  foregroundColor: colorScheme.onSurfaceVariant,
                  iconColor: hintIconColor,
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
                onPressed: showEnterButton ? _evaluateAndComplete : null,
                style: exerciseEnterButtonStyle(context),
                icon: const Icon(Icons.keyboard_return),
                label: const Text('Enter'),
              ),
            ),
          ],
        ),
      );
    }

    final showEnterShortcut = !_hasAnswered &&
        !_waitingForAudio.value &&
        canSubmit &&
        !_inputCardPhysicalBackFaceVisible;
    final showEscapeShortcuts = !_hasAnswered &&
        !_waitingForAudio.value &&
        !_inputCardPhysicalBackFaceVisible;

    final phaseLayout = ClozeExercisePhaseLayout(
      showEvaluationOnly: showEvaluationOnly,
      cardHorizontalPadding: 0,
      card: lessonCard,
      bottomActions: bottomActions,
    );

    return Shortcuts(
      shortcuts: {
        if (showEnterShortcut || (_hasAnswered && !_waitingForAudio.value))
          const SingleActivator(LogicalKeyboardKey.enter):
              const _ClozeFreeNextButtonIntent(),
        if (showEscapeShortcuts)
          const SingleActivator(LogicalKeyboardKey.escape):
              const _ClozeFreeSkipButtonIntent(),
      },
      child: Actions(
        actions: {
          _ClozeFreeNextButtonIntent:
              CallbackAction<_ClozeFreeNextButtonIntent>(
            onInvoke: (_) {
              if (_hasAnswered && !_waitingForAudio.value) {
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
          clipBehavior: Clip.none,
          children: [
            phaseLayout,
            if (learningLemmaId != null &&
                _hasAnswered &&
                _waitingForAudio.value)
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
  }
}
