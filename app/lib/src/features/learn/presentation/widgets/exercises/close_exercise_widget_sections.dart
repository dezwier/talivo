part of 'close_exercise_widget.dart';

/// Native translation line + learning phrase (with blank inputs) +
/// hidden TextField + Skip/Hint/Enter action buttons.
class _CloseExercisePhraseBlock extends StatelessWidget {
  final double contentHorizontalPadding;
  final double keyboardInset;
  final bool showTranslationLine;
  final bool includeBottomSpacing;
  final bool showLearningFlag;
  final String learningFlagLanguageCode;
  final String translationDisplay;
  final String translationWithScript;
  final ({
    String? scriptName,
    String? scriptCode,
    double? learningFontSize
  }) translationLineMeta;
  final bool translationLineEv;
  final bool applyTranslationScriptSizing;
  final LearningFontSizingContext? learningFontSizingContext;
  final List<String> allWords;
  final List<String> wordLeadingPunctuation;
  final List<String> wordTrailingPunctuation;
  final List<int> blankIndices;
  final ({
    String? scriptName,
    String? scriptCode,
    double? learningFontSize
  }) learningScriptMeta;
  final bool applyExerciseSizing;
  final bool closeLearningEv;
  final TextStyle closeBlankTypingStyle;
  final TextStyle closeRevealedPhraseRichBaseStyle;
  final bool hasAnswered;
  final bool waitingForAudio;
  final TextEditingController? inputController;
  final FocusNode? inputFocusNode;
  final Widget Function(int blankIndex,
      {required TextStyle scaledInputBaseStyle}) buildColoredWord;
  final ValueChanged<String> onTextChange;
  final ValueChanged<String> onTextSubmitted;

  const _CloseExercisePhraseBlock({
    required this.contentHorizontalPadding,
    required this.keyboardInset,
    this.showTranslationLine = true,
    this.includeBottomSpacing = true,
    this.showLearningFlag = false,
    this.learningFlagLanguageCode = '',
    required this.translationDisplay,
    required this.translationWithScript,
    required this.translationLineMeta,
    required this.translationLineEv,
    required this.applyTranslationScriptSizing,
    required this.learningFontSizingContext,
    required this.allWords,
    required this.wordLeadingPunctuation,
    required this.wordTrailingPunctuation,
    required this.blankIndices,
    required this.learningScriptMeta,
    required this.applyExerciseSizing,
    required this.closeLearningEv,
    required this.closeBlankTypingStyle,
    required this.closeRevealedPhraseRichBaseStyle,
    required this.hasAnswered,
    required this.waitingForAudio,
    required this.inputController,
    required this.inputFocusNode,
    required this.buildColoredWord,
    required this.onTextChange,
    required this.onTextSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        if (showTranslationLine && translationWithScript.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: contentHorizontalPadding,
            ),
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: textSpansForSingleScriptPhrase(
                    translationDisplay,
                    Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.7),
                            ) ??
                        TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                    scriptName: translationLineMeta.scriptName,
                    scriptCode: translationLineMeta.scriptCode,
                    learningFontSizeFromApi:
                        translationLineMeta.learningFontSize,
                    useTengwarFont: translationLineEv,
                    applyDbScriptSizing: applyTranslationScriptSizing,
                    learningFontSizingContext: learningFontSizingContext,
                  ),
                ),
                textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: contentHorizontalPadding),
          child: LayoutBuilder(
            builder: (context, constraints) {
              Widget leftContent = Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (showLearningFlag && learningFlagLanguageCode.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: LanguageFlagWidget(
                            languageCode: learningFlagLanguageCode,
                            size: 24,
                          ),
                        ),
                      ...List.generate(allWords.length, (index) {
                      final isBlank = blankIndices.contains(index);
                      final blankIndex =
                          isBlank ? blankIndices.indexOf(index) : -1;
                      final leading = index < wordLeadingPunctuation.length
                          ? wordLeadingPunctuation[index]
                          : '';
                      final trailing = index < wordTrailingPunctuation.length
                          ? wordTrailingPunctuation[index]
                          : '';

                      if (isBlank && blankIndex >= 0) {
                        return buildColoredWord(
                          blankIndex,
                          scaledInputBaseStyle: closeBlankTypingStyle,
                        );
                      }
                      final revealedSegment =
                          leading + allWords[index] + trailing;
                      return Text.rich(
                        TextSpan(
                          children: textSpansForSingleScriptPhrase(
                            closeLearningEv
                                ? transcribeToTengwar(revealedSegment)
                                : revealedSegment,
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
                        textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                      );
                    }),
                    ],
                  ),
                ],
              );

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: leftContent),
                ],
              );
            },
          ),
        ),
        if (!hasAnswered &&
            !waitingForAudio &&
            inputController != null &&
            inputFocusNode != null)
          Offstage(
            offstage: true,
            child: TextField(
              controller: inputController,
              focusNode: inputFocusNode,
              autofocus: true,
              showCursor: false,
              cursorColor: Colors.transparent,
              cursorWidth: 0,
              cursorOpacityAnimates: false,
              autocorrect: false,
              enableSuggestions: true,
              enableInteractiveSelection: false,
              onChanged: onTextChange,
              onSubmitted: onTextSubmitted,
              style: const TextStyle(color: Colors.transparent),
              decoration: const InputDecoration(
                border: InputBorder.none,
              ),
            ),
          ),
        if (includeBottomSpacing) SizedBox(height: 16 + keyboardInset),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _CloseExerciseActionButtonsRow extends StatelessWidget {
  final bool showEnterButton;
  final VoidCallback onSkip;
  final VoidCallback onHint;
  final VoidCallback onEnter;

  const _CloseExerciseActionButtonsRow({
    required this.showEnterButton,
    required this.onSkip,
    required this.onHint,
    required this.onEnter,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26.0),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: onSkip,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHigh,
                foregroundColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
                elevation: 1.5,
                shadowColor: Colors.black.withValues(alpha: 0.22),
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
              onPressed: onHint,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHigh,
                foregroundColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
                elevation: 1.5,
                shadowColor: Colors.black.withValues(alpha: 0.22),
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
              onPressed: showEnterButton ? onEnter : null,
              style: FilledButton.styleFrom(
                elevation: 1.5,
                shadowColor: Colors.black.withValues(alpha: 0.22),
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
    );
  }
}

class _CloseExerciseFallbackTurnableCard extends StatelessWidget {
  final String imageUrl;
  final Widget frontContent;
  final Widget backContent;

  const _CloseExerciseFallbackTurnableCard({
    required this.imageUrl,
    required this.frontContent,
    required this.backContent,
  });

  Widget _face(BuildContext context, Widget content) {
    return DecoratedBox(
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
            aspectRatio: 1,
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: content,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TurnableYAxisCard(
      borderRadius: 16,
      outerPadding: EdgeInsets.zero,
      dismissKeyboardOnInteraction: true,
      front: _face(context, frontContent),
      back: _face(context, backContent),
    );
  }
}

/// Post-answer evaluation footer (revealed phrase or evaluation card +
/// optional "Mark as correct" override + bottom slot reserved for the
/// floating Next button).
class _CloseExerciseEvaluationOverlay extends StatelessWidget {
  final double bottomNextButtonSlotHeight;
  final bool showEvaluationOnly;
  final bool canRenderEvaluationCard;
  final Widget Function() buildEvaluationCard;
  final bool closeLearningEv;
  final String originalPhrase;
  final TextStyle closeRevealedPhraseRichBaseStyle;
  final ({
    String? scriptName,
    String? scriptCode,
    double? learningFontSize
  }) learningScriptMeta;
  final bool applyExerciseSizing;
  final LearningFontSizingContext? learningFontSizingContext;
  final bool hasRedLetters;
  final bool markAsCorrectOverride;
  final ValueChanged<bool> onMarkAsCorrectChanged;

  const _CloseExerciseEvaluationOverlay({
    required this.bottomNextButtonSlotHeight,
    required this.showEvaluationOnly,
    required this.canRenderEvaluationCard,
    required this.buildEvaluationCard,
    required this.closeLearningEv,
    required this.originalPhrase,
    required this.closeRevealedPhraseRichBaseStyle,
    required this.learningScriptMeta,
    required this.applyExerciseSizing,
    required this.learningFontSizingContext,
    required this.hasRedLetters,
    required this.markAsCorrectOverride,
    required this.onMarkAsCorrectChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: canRenderEvaluationCard
              ? buildEvaluationCard()
              : Text.rich(
                  TextSpan(
                    children: textSpansForSingleScriptPhrase(
                      closeLearningEv
                          ? transcribeToTengwar(originalPhrase)
                          : originalPhrase,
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
        if (hasRedLetters)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Mark as correct'),
                  Checkbox(
                    value: markAsCorrectOverride,
                    visualDensity: VisualDensity.compact,
                    onChanged: (value) =>
                        onMarkAsCorrectChanged(value ?? false),
                  ),
                ],
              ),
            ),
          ),
        SizedBox(
          height: showEvaluationOnly ? bottomNextButtonSlotHeight : 24,
        ),
      ],
    );
  }
}
