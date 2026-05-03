/// Learning-language lemma font scaling (historically lived here with a client map;
/// per-script sizes now come from the API only — lemma payloads and cached
/// `/languages/{code}/scripts` — see [learningFontSizeFromLanguageScriptRows]).
///
/// Values are relative to the widget base [TextStyle.fontSize] (lemma
/// `script_texts` / root `learning_font_size`, and the same field on cached
/// language script lists).
///
/// Tunings above 1.0 are floored to [kMinimumTunedLearningScriptFontScale].
const double kMinimumTunedLearningScriptFontScale = 1.2;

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

Set<String> scriptCodesFromLanguageScriptPayload(
  List<Map<String, dynamic>>? rows,
) {
  if (rows == null || rows.isEmpty) return {};
  final out = <String>{};
  for (final row in rows) {
    final c = row['script_code'];
    if (c is String && c.trim().isNotEmpty) {
      out.add(c.trim().toLowerCase());
    }
  }
  return out;
}

/// Skips learning-font boosts when the learning language is **single-script**
/// (e.g. Italian = Latin only) and that script is also used by the learner’s
/// **native** language — same alphabet, no readability bump (see `language_script`).
///
/// When [nativeLanguageScripts] is null/empty we cannot prove overlap, so we
/// do **not** skip (multi-script languages like Japanese still get per-script tuning).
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
  final code = scriptCode?.trim().toLowerCase();
  if (code == null || code.isEmpty) return false;

  final learningCodes =
      scriptCodesFromLanguageScriptPayload(learningLanguageScriptsRows);
  if (learningCodes.length != 1 || !learningCodes.contains(code)) {
    return false;
  }

  final nativeCodes =
      scriptCodesFromLanguageScriptPayload(nativeLanguageScriptsRows);
  if (nativeCodes.isEmpty) return false;

  return nativeCodes.contains(code);
}

/// Floors multipliers strictly above 1.0 to [kMinimumTunedLearningScriptFontScale].
double applyMinimumTunedLearningFontMultiplier(double raw) {
  if (raw <= 1.0) return raw;
  return raw < kMinimumTunedLearningScriptFontScale
      ? kMinimumTunedLearningScriptFontScale
      : raw;
}

/// Reads `learning_font_size` for [scriptCode] from cached language script rows
/// (same payload as GET `/languages/{code}/scripts`).
double? learningFontSizeFromLanguageScriptRows({
  String? scriptCode,
  List<Map<String, dynamic>>? rows,
}) {
  final code = scriptCode?.trim().toLowerCase();
  if (code == null || code.isEmpty || rows == null) return null;
  for (final row in rows) {
    final c = row['script_code'];
    if (c is! String || c.trim().toLowerCase() != code) continue;
    final raw = row['learning_font_size'];
    if (raw is num) {
      final v = raw.toDouble();
      return v > 0 ? v : null;
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed > 0) return parsed;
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
