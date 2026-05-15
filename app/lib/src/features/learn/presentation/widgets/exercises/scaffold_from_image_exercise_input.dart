part of 'scaffold_from_image_exercise_widget.dart';

extension _ScaffoldFromImageExerciseInput on _ScaffoldFromImageExerciseWidgetState {
  Widget _buildWordButton(
    BuildContext context,
    String word,
    bool isDisabled, {
    required int availableIndex,
    required String learningLanguageCode,
    required String? scriptName,
    required String? scriptCode,
    required double? learningFontSizeFromApi,
    required bool applyDbScriptSizing,
    LearningFontSizingContext? learningFontSizingContext,
    bool isGraphemeMode = false,
  }) {
    final ev = learningLanguageCode == 'ev';
    final display = ev ? transcribeToTengwar(word) : word;
    final textTheme = Theme.of(context).textTheme;
    final baseFs = textTheme.bodyLarge?.fontSize ?? 16;
    final fontSize = isGraphemeMode
        ? (textTheme.titleLarge?.fontSize ?? baseFs * 1.5)
        : baseFs;
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    final base = TextStyle(
      color: isDisabled
          ? Theme.of(context).colorScheme.onPrimaryContainer
          : Theme.of(context).colorScheme.onSurface,
      fontSize: fontSize,
    );
    final text = Text.rich(
      TextSpan(
        children: textSpansForSingleScriptPhrase(
          display,
          base,
          scriptName: scriptName,
          scriptCode: scriptCode,
          learningFontSizeFromApi: learningFontSizeFromApi,
          useTengwarFont: ev,
          applyDbScriptSizing: applyDbScriptSizing,
          learningFontSizingContext: learningFontSizingContext,
        ),
      ),
      textHeightBehavior: kScriptAwareRichTextHeightBehavior,
    );
    return GestureDetector(
      onTap: isDisabled ? null : () => _handleWordButtonTap(availableIndex),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: isDisabled
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDisabled
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: text,
      ),
    );
  }

  Widget _buildPhraseWordButton(
    BuildContext context,
    String word,
    int index, {
    required String learningLanguageCode,
    required String? scriptName,
    required String? scriptCode,
    required double? learningFontSizeFromApi,
    required bool applyDbScriptSizing,
    LearningFontSizingContext? learningFontSizingContext,
    bool isGraphemeMode = false,
  }) {
    final isCorrect =
        index < _wordCorrectness.length ? _wordCorrectness[index] : null;
    final showFeedback = isCorrect != null;

    Color borderColor;
    Color backgroundColor;
    Color textColor;

    if (showFeedback) {
      if (isCorrect == true) {
        borderColor = Colors.green;
        backgroundColor = Colors.green.withValues(alpha: 0.1);
        textColor = Colors.green.shade700;
      } else {
        borderColor = Colors.red;
        backgroundColor = Colors.red.withValues(alpha: 0.1);
        textColor = Colors.red.shade700;
      }
    } else {
      borderColor = Theme.of(context).colorScheme.primary;
      backgroundColor = Theme.of(context).colorScheme.primaryContainer;
      textColor = Theme.of(context).colorScheme.onPrimaryContainer;
    }

    final textTheme = Theme.of(context).textTheme;
    final baseFs = textTheme.bodyLarge?.fontSize ?? 16;
    final fontSize = isGraphemeMode
        ? (textTheme.titleLarge?.fontSize ?? baseFs * 1.5)
        : baseFs;
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
    final text = Text.rich(
      TextSpan(
        children: textSpansForSingleScriptPhrase(
          learningLanguageCode == 'ev' ? transcribeToTengwar(word) : word,
          TextStyle(
            color: textColor,
            fontSize: fontSize,
          ),
          scriptName: scriptName,
          scriptCode: scriptCode,
          learningFontSizeFromApi: learningFontSizeFromApi,
          useTengwarFont: learningLanguageCode == 'ev',
          applyDbScriptSizing: applyDbScriptSizing,
          learningFontSizingContext: learningFontSizingContext,
        ),
      ),
      textHeightBehavior: kScriptAwareRichTextHeightBehavior,
    );
    return GestureDetector(
      onTap: () => _handlePhraseWordTap(index),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: borderColor,
            width: 1,
          ),
        ),
        child: text,
      ),
    );
  }

  double _selectedUnitHeight(
    BuildContext context, {
    required bool isGraphemeMode,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final baseFs = textTheme.bodyLarge?.fontSize ?? 16;
    final fontSize = isGraphemeMode
        ? (textTheme.titleLarge?.fontSize ?? baseFs * 1.5)
        : baseFs;
    final lineHeight = textTheme.bodyLarge?.height ?? 1.2;
    const verticalPadding = 8.0;
    const borderWidth = 1.0;
    return (fontSize * lineHeight) + (verticalPadding * 2) + (borderWidth * 2);
  }

  @override
}
