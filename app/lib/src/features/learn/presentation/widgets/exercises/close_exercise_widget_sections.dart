part of 'close_exercise_widget.dart';

/// Image at the top of the close exercise (centered, 300x300 max).
class _CloseExerciseImageHeader extends StatelessWidget {
  final String imageUrl;

  const _CloseExerciseImageHeader({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(78.0, 16.0, 78.0, 12),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(
            maxWidth: 300,
            maxHeight: 300,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12.0),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.0),
            child: AspectRatio(
              aspectRatio: 1.0,
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                cacheWidth: 1024,
                cacheHeight: 1024,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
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
          ),
        ),
      ),
    );
  }
}

/// Native translation line + learning phrase (with blank inputs) +
/// hidden TextField + Skip/Hint/Enter action buttons.
class _CloseExercisePhraseBlock extends StatelessWidget {
  final double contentHorizontalPadding;
  final double keyboardInset;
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
  final bool showActionButtons;
  final bool showEnterButton;
  final Widget Function(int blankIndex,
      {required TextStyle scaledInputBaseStyle}) buildColoredWord;
  final VoidCallback onSkip;
  final VoidCallback onHint;
  final VoidCallback onEnter;
  final ValueChanged<String> onTextChange;
  final ValueChanged<String> onTextSubmitted;

  const _CloseExercisePhraseBlock({
    required this.contentHorizontalPadding,
    required this.keyboardInset,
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
    required this.showActionButtons,
    required this.showEnterButton,
    required this.buildColoredWord,
    required this.onSkip,
    required this.onHint,
    required this.onEnter,
    required this.onTextChange,
    required this.onTextSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        if (translationWithScript.isNotEmpty)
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
                    children: List.generate(allWords.length, (index) {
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
        SizedBox(height: 16 + keyboardInset),
        if (showActionButtons)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 60.0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSkip,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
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
                  child: OutlinedButton.icon(
                    onPressed: onHint,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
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
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 38),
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
        const SizedBox(height: 12),
      ],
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
