import 'package:flutter/material.dart';

/// Remove diacritics from text, converting accented letters to their base equivalents.
/// For example: ù -> u, à -> a, é -> e, etc.
String removeClozeDiacritics(String text) {
  const Map<String, String> diacriticsMap = {
    // a variants
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a',
    'ă': 'a', 'ą': 'a',
    'À': 'a', 'Á': 'a', 'Â': 'a', 'Ã': 'a', 'Ä': 'a', 'Å': 'a', 'Ā': 'a',
    'Ă': 'a', 'Ą': 'a',
    // e variants
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e',
    'ę': 'e', 'ě': 'e',
    'È': 'e', 'É': 'e', 'Ê': 'e', 'Ë': 'e', 'Ē': 'e', 'Ĕ': 'e', 'Ė': 'e',
    'Ę': 'e', 'Ě': 'e',
    // i variants
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ĭ': 'i', 'į': 'i',
    'ı': 'i',
    'Ì': 'i', 'Í': 'i', 'Î': 'i', 'Ï': 'i', 'Ī': 'i', 'Ĭ': 'i', 'Į': 'i',
    'İ': 'i',
    // o variants
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o',
    'ŏ': 'o', 'ő': 'o',
    'Ò': 'o', 'Ó': 'o', 'Ô': 'o', 'Õ': 'o', 'Ö': 'o', 'Ø': 'o', 'Ō': 'o',
    'Ŏ': 'o', 'Ő': 'o',
    // u variants
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ŭ': 'u', 'ů': 'u',
    'ű': 'u', 'ų': 'u',
    'Ù': 'u', 'Ú': 'u', 'Û': 'u', 'Ü': 'u', 'Ū': 'u', 'Ŭ': 'u', 'Ů': 'u',
    'Ű': 'u', 'Ų': 'u',
    // y variants
    'ý': 'y', 'ÿ': 'y', 'ŷ': 'y', 'ỳ': 'y', 'ȳ': 'y',
    'Ý': 'y', 'Ÿ': 'y', 'Ŷ': 'y', 'Ỳ': 'y', 'Ȳ': 'y',
    // c variants
    'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'ċ': 'c', 'č': 'c',
    'Ç': 'c', 'Ć': 'c', 'Ĉ': 'c', 'Ċ': 'c', 'Č': 'c',
    // n variants
    'ñ': 'n', 'ń': 'n', 'ņ': 'n', 'ň': 'n', 'ŋ': 'n',
    'Ñ': 'n', 'Ń': 'n', 'Ņ': 'n', 'Ň': 'n', 'Ŋ': 'n',
    // s variants
    'ś': 's', 'ŝ': 's', 'ş': 's', 'š': 's', 'ș': 's',
    'Ś': 's', 'Ŝ': 's', 'Ş': 's', 'Š': 's', 'Ș': 's',
    // z variants
    'ź': 'z', 'ż': 'z', 'ž': 'z',
    'Ź': 'z', 'Ż': 'z', 'Ž': 'z',
    // d variants
    'đ': 'd', 'ď': 'd', 'ð': 'd',
    'Đ': 'd', 'Ď': 'd', 'Ð': 'd',
    // g variants
    'ğ': 'g', 'ĝ': 'g', 'ġ': 'g', 'ģ': 'g',
    'Ğ': 'g', 'Ĝ': 'g', 'Ġ': 'g', 'Ģ': 'g',
    // l variants
    'ł': 'l', 'ľ': 'l', 'ļ': 'l', 'ŀ': 'l',
    'Ł': 'l', 'Ľ': 'l', 'Ļ': 'l', 'Ŀ': 'l',
    // r variants
    'ř': 'r', 'ŕ': 'r', 'ŗ': 'r',
    'Ř': 'r', 'Ŕ': 'r', 'Ŗ': 'r',
    // t variants
    'ţ': 't', 'ť': 't', 'ț': 't',
    'Ţ': 't', 'Ť': 't', 'Ț': 't',
    // h variants
    'ħ': 'h', 'ĥ': 'h',
    'Ħ': 'h', 'Ĥ': 'h',
  };

  String result = text;
  diacriticsMap.forEach((accented, base) {
    result = result.replaceAll(accented, base);
  });
  return result;
}

/// Normalize text for evaluation: lowercase, remove diacritics, then keep only
/// meaningful symbols while stripping punctuation. Keeps apostrophe ('), hyphen (-),
/// and spaces. Multiple spaces are collapsed to one.
/// Used only for comparison; display can show the original with punctuation.
String normalizeClozeText(String text) {
  final lower = text.toLowerCase().trim();
  final noDiacritics = removeClozeDiacritics(lower);
  final buffer = StringBuffer();
  bool lastWasSpace = false;

  for (final char in noDiacritics.characters) {
    final canonical = _canonicalizeRetainedChar(char);
    if (_isWhitespaceChar(char)) {
      if (!lastWasSpace) {
        buffer.write(' ');
        lastWasSpace = true;
      }
      continue;
    }
    if (_isIgnoredPunctuationChar(canonical)) {
      continue;
    }
    buffer.write(canonical);
    lastWasSpace = false;
  }

  return buffer.toString().trim();
}

/// Returns true if input matches expected using normalized comparison
/// (same length and normalized equality).
bool isClozeWordCorrect(String input, String expected) {
  final normalizedInput = normalizeClozeText(input);
  final normalizedExpected = normalizeClozeText(expected);
  return normalizedInput == normalizedExpected &&
      normalizedInput.length == normalizedExpected.length;
}

/// Rich-text spans for “typed vs expected” feedback: compares grapheme-by-grapheme
/// using [normalizeClozeText], but **groups** consecutive matches and consecutive
/// mismatches so strikethrough wrong text and corrections appear as readable blocks
/// instead of alternating letter-by-letter.
List<InlineSpan> buildGroupedClozeDiffSpans({
  required String input,
  required String expected,
  required TextStyle matchStyle,
  required TextStyle wrongSpanStyle,
  required TextStyle correctionSpanStyle,
}) {
  final inputChars = input.characters.toList();
  final expectedChars = expected.characters.toList();
  final compareLength = inputChars.length > expectedChars.length
      ? inputChars.length
      : expectedChars.length;

  final spans = <InlineSpan>[];
  final matchBuf = StringBuffer();
  final wrongBuf = StringBuffer();
  final rightBuf = StringBuffer();
  var inMismatch = false;

  void flushMatch() {
    if (matchBuf.isEmpty) return;
    spans.add(TextSpan(text: matchBuf.toString(), style: matchStyle));
    matchBuf.clear();
  }

  void flushMismatch() {
    if (wrongBuf.isNotEmpty) {
      spans.add(TextSpan(text: wrongBuf.toString(), style: wrongSpanStyle));
      wrongBuf.clear();
    }
    if (rightBuf.isNotEmpty) {
      spans.add(
        TextSpan(text: rightBuf.toString(), style: correctionSpanStyle),
      );
      rightBuf.clear();
    }
  }

  for (int i = 0; i < compareLength; i++) {
    final actual = i < inputChars.length ? inputChars[i] : null;
    final expectedChar = i < expectedChars.length ? expectedChars[i] : null;
    final normalizedActual =
        actual == null ? '' : normalizeClozeText(actual);
    final normalizedExpected =
        expectedChar == null ? '' : normalizeClozeText(expectedChar);
    final isMatch = normalizedActual == normalizedExpected;

    if (isMatch) {
      if (inMismatch) {
        flushMismatch();
        inMismatch = false;
      }
      if (expectedChar != null && expectedChar.isNotEmpty) {
        matchBuf.write(expectedChar);
      }
    } else {
      if (!inMismatch) {
        flushMatch();
        inMismatch = true;
      }
      if (actual != null && actual.isNotEmpty) {
        wrongBuf.write(actual);
      }
      if (expectedChar != null && expectedChar.isNotEmpty) {
        rightBuf.write(expectedChar);
      }
    }
  }

  if (inMismatch) {
    flushMismatch();
  } else {
    flushMatch();
  }

  return spans;
}

/// True if this character is stripped during normalization (punctuation other than ' and -).
/// Such characters are never colored red and do not affect evaluation.
bool isClozeIgnoredPunctuation(String char) {
  if (char.isEmpty) return true;
  final normalized = removeClozeDiacritics(char.toLowerCase());
  if (normalized.isEmpty) return true;
  for (final unit in normalized.characters) {
    if (!_isIgnoredPunctuationChar(unit)) {
      return false;
    }
  }
  return true;
}

/// Neutral color for ignored punctuation in evaluation (never red).
const Color clozeIgnoredPunctuationColor = Colors.grey;

/// Returns one color per character in [input] (green/orange/red/grey).
/// Green: correct position; orange: letter present but wrong position; red: not present.
/// Punctuation other than ' and - gets [clozeIgnoredPunctuationColor] and never red.
List<Color> getClozeLetterColors(String input, String expected) {
  final expectedUnits = normalizeClozeText(expected).characters.toList();
  final inputUnits = normalizeClozeText(input).characters.toList();

  // Build colors for normalized (content-only) positions
  final contentColors = <Color>[];
  for (int letterIndex = 0; letterIndex < inputUnits.length; letterIndex++) {
    if (letterIndex >= expectedUnits.length) {
      contentColors.add(Colors.red);
      continue;
    }

    final inputChar = inputUnits[letterIndex];
    final expectedChar = expectedUnits[letterIndex];

    if (inputChar == expectedChar) {
      contentColors.add(Colors.green);
      continue;
    }

    if (!expectedUnits.contains(inputChar)) {
      contentColors.add(Colors.red);
      continue;
    }

    final greenPositions = <int>{};
    for (int j = 0; j < inputUnits.length && j < expectedUnits.length; j++) {
      if (inputUnits[j] == expectedUnits[j]) {
        greenPositions.add(j);
      }
    }

    int availableForOrange = 0;
    for (int j = 0; j < expectedUnits.length; j++) {
      if (expectedUnits[j] == inputChar && !greenPositions.contains(j)) {
        availableForOrange++;
      }
    }

    int orangeUsedBefore = 0;
    for (int j = 0; j < letterIndex && j < inputUnits.length; j++) {
      if (inputUnits[j] == inputChar && !greenPositions.contains(j)) {
        orangeUsedBefore++;
      }
    }

    if (orangeUsedBefore < availableForOrange) {
      contentColors.add(Colors.orange);
    } else {
      contentColors.add(Colors.red);
    }
  }

  // Map to original input: ignored punctuation -> neutral; content -> contentColors
  final result = <Color>[];
  int contentIndex = 0;
  for (int i = 0; i < input.length; i++) {
    final char = input[i];
    if (isClozeIgnoredPunctuation(char)) {
      result.add(clozeIgnoredPunctuationColor);
    } else if (contentIndex < contentColors.length) {
      result.add(contentColors[contentIndex++]);
    } else {
      result.add(clozeIgnoredPunctuationColor);
    }
  }
  return result;
}

final RegExp _unicodeWhitespaceRegex = RegExp(r'\s', unicode: true);
final RegExp _unicodePunctuationOrSymbolRegex =
    RegExp(r'[\p{P}\p{S}]', unicode: true);

bool _isWhitespaceChar(String char) => _unicodeWhitespaceRegex.hasMatch(char);

bool _isIgnoredPunctuationChar(String char) {
  if (char.isEmpty) return true;
  if (char == "'" || char == '-') return false;
  if (_isWhitespaceChar(char)) return true;
  return _unicodePunctuationOrSymbolRegex.hasMatch(char);
}

String _canonicalizeRetainedChar(String char) {
  switch (char) {
    // Canonicalize apostrophe-like characters to ASCII apostrophe.
    case "'":
    case '’':
    case '‘':
    case 'ʼ':
    case '＇':
    case '՚':
      return "'";
    // Canonicalize hyphen-like characters to ASCII hyphen-minus.
    case '-':
    case '‐':
    case '‑':
    case '‒':
    case '–':
    case '—':
    case '﹘':
    case '﹣':
    case '－':
      return '-';
    default:
      return char;
  }
}
