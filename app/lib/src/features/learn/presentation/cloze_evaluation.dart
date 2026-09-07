import 'dart:math' show max;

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

enum _ClozeAtomKind { eq, del, ins }

class _ClozeAtom {
  const _ClozeAtom(this.kind, this.text);
  final _ClozeAtomKind kind;
  final String text;
}

bool _isWhitespaceOnlySurfaceToken(String t) =>
    t.isNotEmpty && RegExp(r'^\s+$').hasMatch(t);

/// Words / whitespace runs for sentence-level diff (preserves alignment when one
/// token is shorter or missing).
bool clozeSurfaceTokensEqual(String a, String b) {
  if (identical(a, b)) return true;
  if (_isWhitespaceOnlySurfaceToken(a) && _isWhitespaceOnlySurfaceToken(b)) {
    return true;
  }
  return normalizeClozeText(a) == normalizeClozeText(b);
}

List<String> splitClozeSurfaceTokens(String text) {
  if (text.isEmpty) return const [];
  final re = RegExp(r'\s+|[^\s]+');
  return [for (final m in re.allMatches(text)) m.group(0)!];
}

bool _clozeGraphemeUnitsEqual(String a, String b) =>
    normalizeClozeText(a) == normalizeClozeText(b);

/// Longest-common-subsequence backtrack over parallel token/grapheme sequences.
/// Insert/delete ops absorb length differences so later tokens stay aligned.
List<_ClozeAtom> _clozeLcsAtoms(
  List<String> expectedUnits,
  List<String> inputUnits,
  bool Function(String a, String b) unitEqual,
) {
  final n = expectedUnits.length;
  final m = inputUnits.length;
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = 1; i <= n; i++) {
    for (var j = 1; j <= m; j++) {
      if (unitEqual(expectedUnits[i - 1], inputUnits[j - 1])) {
        dp[i][j] = dp[i - 1][j - 1] + 1;
      } else {
        dp[i][j] = max(dp[i - 1][j], dp[i][j - 1]);
      }
    }
  }

  final rev = <_ClozeAtom>[];
  var i = n;
  var j = m;
  while (i > 0 || j > 0) {
    if (i > 0 &&
        j > 0 &&
        unitEqual(expectedUnits[i - 1], inputUnits[j - 1])) {
      rev.add(_ClozeAtom(_ClozeAtomKind.eq, expectedUnits[i - 1]));
      i--;
      j--;
    } else if (j > 0 && (i == 0 || dp[i][j - 1] >= dp[i - 1][j])) {
      rev.add(_ClozeAtom(_ClozeAtomKind.ins, inputUnits[j - 1]));
      j--;
    } else if (i > 0) {
      rev.add(_ClozeAtom(_ClozeAtomKind.del, expectedUnits[i - 1]));
      i--;
    }
  }

  return rev.reversed.toList();
}

List<InlineSpan> _clozeAtomsToGroupedSpans(
  List<_ClozeAtom> atoms, {
  required TextStyle matchStyle,
  required TextStyle wrongSpanStyle,
  required TextStyle correctionSpanStyle,
}) {
  final spans = <InlineSpan>[];
  final matchBuf = StringBuffer();
  final wrongBuf = StringBuffer();
  final rightBuf = StringBuffer();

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

  void openMismatchFromMatch() {
    if (matchBuf.isNotEmpty) flushMatch();
  }

  for (final atom in atoms) {
    switch (atom.kind) {
      case _ClozeAtomKind.eq:
        if (wrongBuf.isNotEmpty || rightBuf.isNotEmpty) {
          flushMismatch();
        }
        matchBuf.write(atom.text);
      case _ClozeAtomKind.del:
        openMismatchFromMatch();
        rightBuf.write(atom.text);
      case _ClozeAtomKind.ins:
        openMismatchFromMatch();
        wrongBuf.write(atom.text);
    }
  }

  if (wrongBuf.isNotEmpty || rightBuf.isNotEmpty) {
    flushMismatch();
  } else {
    flushMatch();
  }

  return spans;
}

/// Rich-text spans for “typed vs expected” feedback using **alignment-aware** diff:
/// sentences are compared on whitespace-separated tokens; single-token answers fall
/// back to grapheme clusters. Uses [normalizeClozeText] only for equality checks.
/// Inserts/deletes no longer shift later matches (e.g. `che` vs `quando`).
List<InlineSpan> buildGroupedClozeDiffSpans({
  required String input,
  required String expected,
  required TextStyle matchStyle,
  required TextStyle wrongSpanStyle,
  required TextStyle correctionSpanStyle,
}) {
  final useWhitespaceSplit =
      RegExp(r'\s').hasMatch(expected) || RegExp(r'\s').hasMatch(input);
  final List<String> expectedUnits;
  final List<String> inputUnits;
  final bool Function(String a, String b) unitEqual;

  if (useWhitespaceSplit) {
    expectedUnits = splitClozeSurfaceTokens(expected);
    inputUnits = splitClozeSurfaceTokens(input);
    unitEqual = clozeSurfaceTokensEqual;
  } else {
    expectedUnits = expected.characters.toList();
    inputUnits = input.characters.toList();
    unitEqual = _clozeGraphemeUnitsEqual;
  }

  final atoms = _clozeLcsAtoms(expectedUnits, inputUnits, unitEqual);
  return _clozeAtomsToGroupedSpans(
    atoms,
    matchStyle: matchStyle,
    wrongSpanStyle: wrongSpanStyle,
    correctionSpanStyle: correctionSpanStyle,
  );
}

/// Applies one hint step: inserts expected text for the **first** mismatch region
/// from [expected], skipping what the user typed there. Uses token alignment when
/// whitespace is present; otherwise adjusts one grapheme (legacy behavior).
String clozeHintReplaceFirstDifference(String input, String expected) {
  final useWhitespace =
      RegExp(r'\s').hasMatch(expected) || RegExp(r'\s').hasMatch(input);
  if (!useWhitespace) {
    return _clozeSingleGraphemeHint(input, expected);
  }

  final expToks = splitClozeSurfaceTokens(expected);
  final inpToks = splitClozeSurfaceTokens(input);
  final atoms = _clozeLcsAtoms(expToks, inpToks, clozeSurfaceTokensEqual);

  final out = StringBuffer();
  var applied = false;
  var idx = 0;

  while (idx < atoms.length) {
    final atom = atoms[idx];
    if (atom.kind == _ClozeAtomKind.eq) {
      out.write(atom.text);
      idx++;
      continue;
    }

    if (!applied) {
      final correction = StringBuffer();
      while (idx < atoms.length && atoms[idx].kind != _ClozeAtomKind.eq) {
        if (atoms[idx].kind == _ClozeAtomKind.del) {
          correction.write(atoms[idx].text);
        }
        idx++;
      }
      out.write(correction.toString());
      applied = true;
      continue;
    }

    while (idx < atoms.length && atoms[idx].kind != _ClozeAtomKind.eq) {
      if (atoms[idx].kind == _ClozeAtomKind.ins) {
        out.write(atoms[idx].text);
      }
      idx++;
    }
  }

  return out.toString();
}

String _clozeSingleGraphemeHint(String input, String expected) {
  final expectedChars = expected.characters.toList();
  final inputChars = input.characters.toList();
  final compareLength =
      max(expectedChars.length, inputChars.length);
  int? fixIndex;
  var replacement = '';
  for (var i = 0; i < compareLength; i++) {
    final exp = i < expectedChars.length ? expectedChars[i] : '';
    final act = i < inputChars.length ? inputChars[i] : '';
    if (normalizeClozeText(act) != normalizeClozeText(exp)) {
      fixIndex = i;
      replacement = exp;
      break;
    }
  }
  if (fixIndex == null) return input;

  final updatedChars = List<String>.from(inputChars);
  if (fixIndex < updatedChars.length) {
    updatedChars[fixIndex] = replacement;
  } else if (replacement.isNotEmpty) {
    updatedChars.add(replacement);
  }
  return updatedChars.join();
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
