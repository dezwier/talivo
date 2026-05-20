part of 'close_exercise_widget.dart';

extension _CloseExerciseBlankRendering on _CloseExerciseWidgetState {
  /// Floor so short-word blanks still feel like tappable text fields.
  static const _blankFieldMinWidth = 36.0;

  /// Minimum inner width so the blank reads like an [InputDecoration]-sized field.
  double _minBlankFieldInnerWidth(TextStyle style, int normalizedCharCount) {
    final n = normalizedCharCount <= 0 ? 1 : normalizedCharCount;
    final painter = TextPainter(
      text: TextSpan(text: 'M' * n, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.size.width;
  }

  /// Outlined, filled container matching Material text fields (visual only).
  Widget _wrapBlankAsTextField({
    required Widget child,
    required TextStyle measureStyle,
    required int normalizedCharCount,
    required bool isCurrentBlank,
    required bool isFullyTyped,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final innerMin =
        _minBlankFieldInnerWidth(measureStyle, normalizedCharCount);
    final fieldMinWidth = (innerMin + 8).clamp(_blankFieldMinWidth, double.infinity);
    final canEdit = !_hasAnswered && !_waitingForAudio.value;
    final focusedOutline = canEdit && isCurrentBlank;
    const borderWidth = 1.5;

    return Container(
      constraints: BoxConstraints(minWidth: fieldMinWidth),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: focusedOutline
              ? scheme.primary.withValues(alpha: 0.78)
              : scheme.outline.withValues(alpha: 0.3),
          width: borderWidth,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  /// Build a RichText widget for a completed word with colored letters.
  Widget _buildColoredWord(
    int blankIndex, {
    required TextStyle scaledInputBaseStyle,
    String? wordScriptLabel,
  }) {
    if (blankIndex >= _blankIndices.length) return const SizedBox.shrink();

    final wordIndex = _blankIndices[blankIndex];
    final expectedWord = _allWords[wordIndex];
    final leadingPunct = wordIndex < _wordLeadingPunctuation.length
        ? _wordLeadingPunctuation[wordIndex]
        : '';
    final trailingPunct = wordIndex < _wordTrailingPunctuation.length
        ? _wordTrailingPunctuation[wordIndex]
        : '';
    final input =
        blankIndex < _blankInputs.length ? _blankInputs[blankIndex] : '';
    final isWordCorrect =
        blankIndex < _isCorrect.length ? _isCorrect[blankIndex] : false;
    final isCurrentBlank = blankIndex == _currentBlankIndex;

    final baseTextStyle = scaledInputBaseStyle;
    final punctAdjacentStyle = scaledInputBaseStyle.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    );

    Widget wordWidget;
    final normalizedExpected = normalizeClozeText(expectedWord);
    final normalizedInput = normalizeClozeText(input);
    final isFullyTyped = normalizedInput.characters.length ==
        normalizedExpected.characters.length;

    if (!_isEvaluated || !isFullyTyped) {
      final spans = <TextSpan>[];

      for (int i = 0; i < input.length; i++) {
        final isWordFilled = normalizedInput.characters.length >=
            normalizedExpected.characters.length;
        spans.add(TextSpan(
          text: input[i],
          style: baseTextStyle.copyWith(
            color: (_isEvaluated && isWordCorrect)
                ? Colors.green
                : (isCurrentBlank && !isWordFilled
                    ? Colors.grey[800]
                    : Theme.of(context).colorScheme.onSurface),
          ),
        ));
      }

      final remainingChars = normalizedExpected.characters.length -
          normalizedInput.characters.length;
      if (remainingChars > 0) {
        final scheme = Theme.of(context).colorScheme;
        final placeholderStyle = baseTextStyle.copyWith(
          color: scheme.onSurfaceVariant.withValues(
            alpha: isCurrentBlank ? 0.75 : 0.55,
          ),
          fontWeight: FontWeight.w600,
        );
        String placeholderText;
        if (isCurrentBlank &&
            !_hasAnswered &&
            !_waitingForAudio.value &&
            _showBlinkCursor) {
          final slots = List<String>.filled(remainingChars, '_');
          slots[0] = '\u2007';
          placeholderText = slots.join('\u2009');
        } else {
          placeholderText =
              List<String>.filled(remainingChars, '_').join('\u2009');
        }
        spans.add(TextSpan(text: placeholderText, style: placeholderStyle));
      }
      wordWidget = _wrapBlankAsTextField(
        measureStyle: baseTextStyle,
        normalizedCharCount: normalizedExpected.characters.length,
        isCurrentBlank: isCurrentBlank,
        isFullyTyped: isFullyTyped,
        child: DefaultTextStyle(
          style: baseTextStyle,
          child: Text.rich(
            TextSpan(children: spans),
          ),
        ),
      );
    } else if (isWordCorrect) {
      wordWidget = Text(
        expectedWord,
        style: baseTextStyle.copyWith(
          color: Colors.green,
        ),
      );
    } else {
      final scheme = Theme.of(context).colorScheme;
      final spans = buildGroupedClozeDiffSpans(
        input: input,
        expected: expectedWord,
        matchStyle:
            baseTextStyle.copyWith(color: scheme.onSurface),
        wrongSpanStyle: baseTextStyle.copyWith(
          color: Colors.red,
          decoration: TextDecoration.lineThrough,
          decorationColor: Colors.red,
        ),
        correctionSpanStyle: baseTextStyle.copyWith(
          color: Colors.green,
          fontWeight: FontWeight.w600,
        ),
      );

      wordWidget = DefaultTextStyle(
        style: baseTextStyle,
        child: Text.rich(
          TextSpan(
            children: spans,
          ),
        ),
      );
    }

    final showWordScriptLabel = wordScriptLabel != null &&
        wordScriptLabel.isNotEmpty &&
        blankIndex == _blankIndices.length - 1;

    return GestureDetector(
      onTap: () => _handleBlankTap(blankIndex),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leadingPunct.isNotEmpty)
            Text(
              leadingPunct,
              style: punctAdjacentStyle,
            ),
          wordWidget,
          if (trailingPunct.isNotEmpty)
            Text(
              trailingPunct,
              style: punctAdjacentStyle,
            ),
          if (showWordScriptLabel)
            buildExerciseInlineScriptLabel(context, wordScriptLabel),
        ],
      ),
    );
  }
}
