part of 'close_exercise_widget.dart';

/// Intent for Next button action
class _NextButtonIntent extends Intent {
  const _NextButtonIntent();
}

/// TextInputFormatter that only allows letters, numbers, hyphens, and apostrophes
class _LettersHyphenApostropheInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Allow letters (including Unicode letters for accented characters), numbers, hyphens, and apostrophes
    final allowedPattern = RegExp(r"^[a-zA-Z0-9\u00C0-\u017F\-']*$");

    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Filter out any characters that don't match the pattern
    final filteredText = newValue.text
        .split('')
        .where((char) => allowedPattern.hasMatch(char))
        .join('');

    // If the filtered text is different, return the old value with the filtered text
    if (filteredText != newValue.text) {
      return TextEditingValue(
        text: filteredText,
        selection: TextSelection.collapsed(offset: filteredText.length),
      );
    }

    return newValue;
  }
}
