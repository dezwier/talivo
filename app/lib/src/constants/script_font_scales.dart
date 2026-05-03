/// Learning-language lemma font scaling (historically lived here with a client map;
/// per-script sizes now come from the API only — lemma payloads and cached
/// `/languages/{code}/scripts` — see [learningFontSizeFromLanguageScriptRows]).
///
/// Values are relative to the widget base [TextStyle.fontSize] (lemma
/// `script_texts` / root `learning_font_size`, and the same field on cached
/// language script lists).
///
/// [latin] and [latin_translit] are treated as one script for sizing (DB ids 1 & 2).
///
/// Tunings above 1.0 are floored to [kMinimumTunedLearningScriptFontScale].
const double kMinimumTunedLearningScriptFontScale = 1.2;

/// Canonical key for Latin vs Latin transliteration rows (`latin`, `latin_translit`).
const String kLatinScriptSizingGroup = '__latin__';

bool isLatinScriptFamilyCode(String normalizedCode) {
  return normalizedCode == 'latin' || normalizedCode == 'latin_translit';
}

/// Maps [latin] / [latin_translit] to [kLatinScriptSizingGroup]; other codes lowercased.
String canonicalScriptCodeForLearningFontSizing(String? scriptCode) {
  final c = scriptCode?.trim().toLowerCase();
  if (c == null || c.isEmpty) return '';
  if (isLatinScriptFamilyCode(c)) return kLatinScriptSizingGroup;
  return c;
}

/// Optional context for [learningFontSizeScaleForLemma] (cached `/languages/…/scripts` rows).
class LearningFontSizingContext {
  const LearningFontSizingContext({
    this.sessionLearningLanguageCode,
    this.sessionNativeLanguageCode,
    this.learningLanguageScripts,
    this.nativeLanguageScripts,
  });

  final String? sessionLearningLanguageCode;
  final String? sessionNativeLanguageCode;
  final List<Map<String, dynamic>>? learningLanguageScripts;
  final List<Map<String, dynamic>>? nativeLanguageScripts;
}

Set<String> canonicalScriptKeysFromLanguageScriptPayload(
  List<Map<String, dynamic>>? rows,
) {
  if (rows == null || rows.isEmpty) return {};
  final out = <String>{};
  for (final row in rows) {
    final c = row['script_code'];
    if (c is String && c.trim().isNotEmpty) {
      out.add(canonicalScriptCodeForLearningFontSizing(c));
    }
  }
  return out;
}

/// Skips learning-font boosts when the learner already reads the same alphabet.
///
/// **Latin family** ([latin], [latin_translit]): skip if the native language is
/// **Latin-only** (canonical script set is exactly `{_latin}`), e.g. English —
/// even when the learning language is multi-script (Japanese romaji row).
///
/// **Other scripts:** skip only when both languages are **single-script** and
/// that script matches the lemma (e.g. Italian + Dutch both only Latin).
///
/// Multi-script natives (e.g. Japanese) still get boosts on non-Latin rows and
/// on Latin when learning a Latin-only language (Italian) from a Japanese native.
///
/// When script lists are null/empty we do **not** skip.
bool shouldSkipLearningFontSizingSharedSingleScriptWithNative({
  required String? sessionLearningLanguageCode,
  required String? sessionNativeLanguageCode,
  required String? scriptCode,
  List<Map<String, dynamic>>? learningLanguageScriptsRows,
  List<Map<String, dynamic>>? nativeLanguageScriptsRows,
}) {
  final learn = sessionLearningLanguageCode?.trim().toLowerCase();
  final native = sessionNativeLanguageCode?.trim().toLowerCase();
  if (learn == null ||
      learn.isEmpty ||
      native == null ||
      native.isEmpty ||
      learn == native) {
    return false;
  }
  final lemmaCanon = canonicalScriptCodeForLearningFontSizing(scriptCode);
  if (lemmaCanon.isEmpty) return false;

  final learningKeys =
      canonicalScriptKeysFromLanguageScriptPayload(learningLanguageScriptsRows);
  final nativeKeys =
      canonicalScriptKeysFromLanguageScriptPayload(nativeLanguageScriptsRows);
  if (nativeKeys.isEmpty) return false;

  // Romaji / Latin lemma: no boost when native reads Latin only (en, nl, …).
  if (lemmaCanon == kLatinScriptSizingGroup) {
    if (nativeKeys.length == 1 &&
        nativeKeys.contains(kLatinScriptSizingGroup)) {
      return true;
    }
  }

  if (learningKeys.length != 1 || !learningKeys.contains(lemmaCanon)) {
    return false;
  }
  if (nativeKeys.length != 1 || !nativeKeys.contains(lemmaCanon)) {
    return false;
  }

  return true;
}

/// Floors multipliers strictly above 1.0 to [kMinimumTunedLearningScriptFontScale].
double applyMinimumTunedLearningFontMultiplier(double raw) {
  if (raw <= 1.0) return raw;
  return raw < kMinimumTunedLearningScriptFontScale
      ? kMinimumTunedLearningScriptFontScale
      : raw;
}

double? _learningFontSizeFromRow(Map<String, dynamic> row) {
  final raw = row['learning_font_size'];
  if (raw is num) {
    final v = raw.toDouble();
    return v > 0 ? v : null;
  }
  if (raw is String) {
    final parsed = double.tryParse(raw.trim());
    if (parsed != null && parsed > 0) return parsed;
  }
  return null;
}

/// Reads `learning_font_size` for [scriptCode] from cached language script rows
/// (same payload as GET `/languages/{code}/scripts`).
///
/// [latin] and [latin_translit] rows satisfy each other's [scriptCode] lookup.
double? learningFontSizeFromLanguageScriptRows({
  String? scriptCode,
  List<Map<String, dynamic>>? rows,
}) {
  final code = scriptCode?.trim().toLowerCase();
  if (code == null || code.isEmpty || rows == null) return null;
  for (final row in rows) {
    final c = row['script_code'];
    if (c is! String || c.trim().toLowerCase() != code) continue;
    final v = _learningFontSizeFromRow(row);
    if (v != null) return v;
  }
  if (isLatinScriptFamilyCode(code)) {
    for (final row in rows) {
      final c = row['script_code'];
      if (c is! String) continue;
      final rc = c.trim().toLowerCase();
      if (!isLatinScriptFamilyCode(rc)) continue;
      final v = _learningFontSizeFromRow(row);
      if (v != null) return v;
    }
  }
  return null;
}

/// Resolves scale from lemma/API field, else [fallbackLanguageScriptRows], else 1.0.
double learningFontSizeScale({
  double? learningFontSizeFromApi,
  String? scriptCode,
  List<Map<String, dynamic>>? fallbackLanguageScriptRows,
}) {
  final v = learningFontSizeFromApi;
  if (v != null && v > 0) return v;
  final fromRows = learningFontSizeFromLanguageScriptRows(
    scriptCode: scriptCode,
    rows: fallbackLanguageScriptRows,
  );
  if (fromRows != null && fromRows > 0) return fromRows;
  return 1.0;
}

/// [learningFontSizeScale] plus native single-script gate and tuned minimum.
double learningFontSizeScaleForLemma({
  double? learningFontSizeFromApi,
  String? scriptCode,
  LearningFontSizingContext? sizingContext,
}) {
  final ctx = sizingContext;
  if (ctx != null &&
      shouldSkipLearningFontSizingSharedSingleScriptWithNative(
        sessionLearningLanguageCode: ctx.sessionLearningLanguageCode,
        sessionNativeLanguageCode: ctx.sessionNativeLanguageCode,
        scriptCode: scriptCode,
        learningLanguageScriptsRows: ctx.learningLanguageScripts,
        nativeLanguageScriptsRows: ctx.nativeLanguageScripts,
      )) {
    return 1.0;
  }
  final raw = learningFontSizeScale(
    learningFontSizeFromApi: learningFontSizeFromApi,
    scriptCode: scriptCode,
    fallbackLanguageScriptRows: ctx?.learningLanguageScripts,
  );
  return applyMinimumTunedLearningFontMultiplier(raw);
}
