part of 'cloze_free_exercise_widget.dart';

extension _ClozeFreeExerciseContent on _ClozeFreeExerciseWidgetState {
  Widget _buildClozeFreeExerciseBody(BuildContext context) {
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = exerciseImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    final unavailable = typedExerciseUnavailable(
      context,
      imageUrl: imageUrl,
      hasPhrase: learningLemma != null && originalPhrase.isNotEmpty,
      onSkip: widget.onComplete,
    );
    if (unavailable != null) return unavailable;

    final lemma = TypedExerciseLemma(context, widget, learningLemma!);
    final learningFlagLanguageCode = lemma.flagLanguageCode;
    final clozeTypingStyle = scriptScaledLemmaTextStyle(
      lemma.phraseRichBaseStyle,
      scriptName: lemma.scriptMeta.scriptName,
      scriptCode: lemma.scriptMeta.scriptCode,
      learningFontSizeFromApi: lemma.scriptMeta.learningFontSize,
      disableScaling: lemma.isEv,
      applyDbScriptSizing: lemma.applyExerciseSizing,
      learningFontSizingContext: lemma.learningFontSizingContext,
    );
    final entryKindForHint = lemma.evalEntryKind ??
        entryKindFromLemmaJson(learningLemma)?.trim().toLowerCase();
    final l10n = AppLocalizations.of(context)!;
    Language? hintLanguageMeta;
    for (final lg in lemma.languages) {
      if (lg.code.toLowerCase() == learningFlagLanguageCode) {
        hintLanguageMeta = lg;
        break;
      }
    }
    final resolvedHintLanguageName = hintLanguageMeta != null
        ? getLanguageDisplayName(context, hintLanguageMeta)
        : (learningFlagLanguageCode.isNotEmpty
            ? learningFlagLanguageCode.toUpperCase()
            : '?');
    final scriptLabel = lemma.scriptLabel;
    final isWordEntry = entryKindForHint == 'word';
    final showWordScriptLabel = isWordEntry && scriptLabel != null;
    final inputHintText = isWordEntry
        ? (showWordScriptLabel ? scriptLabel : null)
        : scriptLabel != null
            ? l10n.learnClozeFreeInputHintScript(scriptLabel)
            : l10n
                .learnClozeFreeInputHintFullSentence(resolvedHintLanguageName);

    final userText = _inputController.text.trim();
    final canSubmit = userText.isNotEmpty || hintUsed;
    final showEnterButton = canInteract && canSubmit;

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
      spans.addAll(
        hasRedLetters
            ? clozeDiffSpans(
                clozeTypingStyle,
                input: _inputController.text.trim(),
                expected: originalPhrase,
              )
            : [TextSpan(text: originalPhrase, style: clozeTypingStyle)],
      );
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

    return TypedExerciseContent(
      host: this,
      lemma: lemma,
      imageUrl: imageUrl!,
      cardKeyPrefix: 'cloze_free_card_',
      showDescriptionOnInput: isWordEntry,
      input: buildExerciseInputField(),
      fallbackEvaluation: buildEvaluationPhrase(),
      evaluationInput: _inputController.text.trim(),
      canSubmit: canSubmit,
      onSubmit: _evaluateAndComplete,
      onSkip: _handleSkip,
      onHint: _handleHint,
      escapeSkips: true,
    );
  }
}
