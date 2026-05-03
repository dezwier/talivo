/// Font-size multipliers for lemma lines (Flutter UI), keyed by **database**
/// [`Script.name`](api/app/models/script.py) — same strings as the `script`
/// table (seed: [`api/alembic/versions/113_lemma_script_model.py`](api/alembic/versions/113_lemma_script_model.py)).
///
/// Values multiply the widget’s base [TextStyle.fontSize]. Scripts not listed
/// here use `1.0`. Adjust this map to tune readability per writing system.
const Map<String, double> kScriptFontSizeMultipliers = {
  'Kanji': 1.52,
  'Hiragana': 1.12,
  'Katakana': 1.28,
  // Mandarin (zh): Han script rows in DB — same visual need as Kanji
  'Chinese Simplified': 1.28,
  'Chinese Traditional': 1.28,
  'Arabic': 1.35,
  'Thai': 1.22,
};

/// `script.code` (lowercase) → `script.name` for resolving multipliers when
/// only [LemmaResponse.script_code] is present. Must stay aligned with DB seed.
const Map<String, String> kDbScriptCodeToScriptName = {
  'latin': 'Latin',
  'latin_translit': 'Latin (Transliteration)',
  'hiragana': 'Hiragana',
  'katakana': 'Katakana',
  'kanji': 'Kanji',
  'han_simplified': 'Chinese Simplified',
  'han_traditional': 'Chinese Traditional',
  'hangul': 'Hangul',
  'cyrillic': 'Cyrillic',
  'greek': 'Greek',
  'armenian': 'Armenian',
  'georgian': 'Georgian',
  'arabic': 'Arabic',
  'hebrew': 'Hebrew',
  'syriac': 'Syriac',
  'devanagari': 'Devanagari',
  'bengali': 'Bengali',
  'gurmukhi': 'Gurmukhi',
  'gujarati': 'Gujarati',
  'oriya': 'Oriya',
  'tamil': 'Tamil',
  'telugu': 'Telugu',
  'kannada': 'Kannada',
  'malayalam': 'Malayalam',
  'sinhala': 'Sinhala',
  'thai': 'Thai',
  'lao': 'Lao',
  'khmer': 'Khmer',
  'myanmar': 'Myanmar',
  'mongolian_traditional': 'Mongolian (Traditional)',
  'geez': 'Geʽez (Ethiopic)',
  'tifinagh': 'Tifinagh',
  'canadian_aboriginal': 'Canadian Aboriginal Syllabics',
  'thaana': 'Thaana',
  'nko': 'N’Ko',
  'vai': 'Vai',
};

/// Multiplier for one DB script row (`Script.name` and/or `script.code`).
double scriptFontSizeMultiplier({
  String? scriptName,
  String? scriptCode,
  Map<String, double>? multipliers,
}) {
  final map = multipliers ?? kScriptFontSizeMultipliers;
  if (map.isEmpty) return 1.0;

  final name = scriptName?.trim();
  if (name != null && name.isNotEmpty) {
    final byName = map[name];
    if (byName != null) return byName;
  }

  final code = scriptCode?.trim().toLowerCase();
  if (code != null && code.isNotEmpty) {
    final resolvedName = kDbScriptCodeToScriptName[code];
    if (resolvedName != null) {
      final byResolved = map[resolvedName];
      if (byResolved != null) return byResolved;
    }
  }

  return 1.0;
}
