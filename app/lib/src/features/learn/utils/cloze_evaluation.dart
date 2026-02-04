import 'package:flutter/material.dart';

/// Remove diacritics from text, converting accented letters to their base equivalents.
/// For example: ù -> u, à -> a, é -> e, etc.
String removeClozeDiacritics(String text) {
  const Map<String, String> diacriticsMap = {
    // a variants
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a', 'ą': 'a',
    'À': 'a', 'Á': 'a', 'Â': 'a', 'Ã': 'a', 'Ä': 'a', 'Å': 'a', 'Ā': 'a', 'Ă': 'a', 'Ą': 'a',
    // e variants
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e', 'ę': 'e', 'ě': 'e',
    'È': 'e', 'É': 'e', 'Ê': 'e', 'Ë': 'e', 'Ē': 'e', 'Ĕ': 'e', 'Ė': 'e', 'Ę': 'e', 'Ě': 'e',
    // i variants
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ĭ': 'i', 'į': 'i', 'ı': 'i',
    'Ì': 'i', 'Í': 'i', 'Î': 'i', 'Ï': 'i', 'Ī': 'i', 'Ĭ': 'i', 'Į': 'i', 'İ': 'i',
    // o variants
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', 'ŏ': 'o', 'ő': 'o',
    'Ò': 'o', 'Ó': 'o', 'Ô': 'o', 'Õ': 'o', 'Ö': 'o', 'Ø': 'o', 'Ō': 'o', 'Ŏ': 'o', 'Ő': 'o',
    // u variants
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ŭ': 'u', 'ů': 'u', 'ű': 'u', 'ų': 'u',
    'Ù': 'u', 'Ú': 'u', 'Û': 'u', 'Ü': 'u', 'Ū': 'u', 'Ŭ': 'u', 'Ů': 'u', 'Ű': 'u', 'Ų': 'u',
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
/// letters, numbers, apostrophe ('), hyphen (-), and spaces. All other punctuation
/// (comma, dot, ! ? : ; " etc.) is stripped. Multiple spaces are collapsed to one.
/// Used only for comparison; display can show the original with punctuation.
String normalizeClozeText(String text) {
  final lower = text.toLowerCase().trim();
  final noDiacritics = removeClozeDiacritics(lower);
  // Keep only letters, digits, apostrophe, hyphen, space
  final onlyLettersNumbersApostropheHyphenSpace =
      noDiacritics.replaceAll(RegExp(r"[^a-z0-9'\- ]"), '');
  return onlyLettersNumbersApostropheHyphenSpace
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Returns true if input matches expected using normalized comparison
/// (same length and normalized equality).
bool isClozeWordCorrect(String input, String expected) {
  final normalizedInput = normalizeClozeText(input);
  final normalizedExpected = normalizeClozeText(expected);
  return normalizedInput == normalizedExpected &&
      normalizedInput.length == normalizedExpected.length;
}

/// Returns one color per character in [input] (green/orange/red).
/// Green: correct position; orange: letter present but wrong position; red: not present.
/// Operates on normalized strings but returns colors for the original [input] character count.
List<Color> getClozeLetterColors(String input, String expected) {
  final expectedNormalized = normalizeClozeText(expected);
  final inputNormalized = normalizeClozeText(input);
  final len = input.length;
  final colors = <Color>[];

  for (int letterIndex = 0; letterIndex < inputNormalized.length; letterIndex++) {
    if (letterIndex >= expectedNormalized.length) {
      colors.add(Colors.red);
      continue;
    }

    final inputChar = inputNormalized[letterIndex];
    final expectedChar = expectedNormalized[letterIndex];

    if (inputChar == expectedChar) {
      colors.add(Colors.green);
      continue;
    }

    if (!expectedNormalized.contains(inputChar)) {
      colors.add(Colors.red);
      continue;
    }

    // Letter exists but in wrong position - green/orange assignment
    final greenPositions = <int>{};
    for (int j = 0; j < inputNormalized.length && j < expectedNormalized.length; j++) {
      if (inputNormalized[j] == expectedNormalized[j]) {
        greenPositions.add(j);
      }
    }

    int availableForOrange = 0;
    for (int j = 0; j < expectedNormalized.length; j++) {
      if (expectedNormalized[j] == inputChar && !greenPositions.contains(j)) {
        availableForOrange++;
      }
    }

    int orangeUsedBefore = 0;
    for (int j = 0; j < letterIndex && j < inputNormalized.length; j++) {
      if (inputNormalized[j] == inputChar && !greenPositions.contains(j)) {
        orangeUsedBefore++;
      }
    }

    if (orangeUsedBefore < availableForOrange) {
      colors.add(Colors.orange);
    } else {
      colors.add(Colors.red);
    }
  }

  // Return exactly one color per character in original input (pad with red if normalized was shorter).
  while (colors.length < len) {
    colors.add(Colors.red);
  }
  return colors.length > len ? colors.sublist(0, len) : colors;
}
