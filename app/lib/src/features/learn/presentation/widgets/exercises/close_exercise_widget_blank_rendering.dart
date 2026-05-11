part of 'close_exercise_widget.dart';

extension _CloseExerciseBlankRendering on _CloseExerciseWidgetState {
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
    final canEdit = !_hasAnswered && !_waitingForAudio.value;
    final focusedOutline = canEdit && isCurrentBlank;
    const borderWidth = 1.5;

    return Container(
      constraints: BoxConstraints(minWidth: innerMin + 8),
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
      final spans = <TextSpan>[];
      final inputChars = input.characters.toList();
      final expectedChars = expectedWord.characters.toList();
      final compareLength = inputChars.length > expectedChars.length
          ? inputChars.length
          : expectedChars.length;

      for (int i = 0; i < compareLength; i++) {
        final actual = i < inputChars.length ? inputChars[i] : null;
        final expected = i < expectedChars.length ? expectedChars[i] : null;
        final normalizedActual =
            actual == null ? '' : normalizeClozeText(actual);
        final normalizedExpected =
            expected == null ? '' : normalizeClozeText(expected);
        final isMatch = normalizedActual == normalizedExpected;

        if (isMatch) {
          if (expected != null) {
            spans.add(
              TextSpan(
                text: expected,
                style: baseTextStyle.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            );
          }
          continue;
        }

        if (actual != null && actual.isNotEmpty) {
          spans.add(
            TextSpan(
              text: actual,
              style: baseTextStyle.copyWith(
                color: Colors.red,
                decoration: TextDecoration.lineThrough,
                decorationColor: Colors.red,
              ),
            ),
          );
        }
        if (expected != null && expected.isNotEmpty) {
          spans.add(
            TextSpan(
              text: expected,
              style: baseTextStyle.copyWith(
                color: Colors.green,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
      }

      wordWidget = DefaultTextStyle(
        style: baseTextStyle,
        child: Text.rich(
          TextSpan(
            children: spans,
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _handleBlankTap(blankIndex),
      child: Row(
        mainAxisSize: MainAxisSize.min,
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
        ],
      ),
    );
  }
}
