import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/script_font_scales.dart';

/// [script_name] / [script_code] / optional [learning_font_size] from API lemma JSON.
({String? scriptName, String? scriptCode, double? learningFontSize})
    scriptMetaFromLemmaJson(
  Map<String, dynamic>? lemma,
) {
  if (lemma == null) {
    return (scriptName: null, scriptCode: null, learningFontSize: null);
  }
  final name = lemma['script_name'];
  final code = lemma['script_code'];
  final rawLf = lemma['learning_font_size'];
  double? learningFontSize;
  if (rawLf is num) {
    learningFontSize = rawLf.toDouble();
  } else if (rawLf is String) {
    learningFontSize = double.tryParse(rawLf.trim());
  }
  return (
    scriptName: name is String && name.trim().isNotEmpty ? name.trim() : null,
    scriptCode: code is String && code.trim().isNotEmpty ? code.trim() : null,
    learningFontSize: learningFontSize,
  );
}

/// DB script font multipliers apply only when the lemma’s [language_code] matches
/// the session **learning** language (e.g. [Exercise.learningLanguage], dictionary
/// [DictionaryItemWidget.targetLanguageCode]).
bool applyDbScriptFontSizingForLemma(
  String lemmaLanguageCode,
  String? sessionLearningLanguageCode,
) {
  final learn = sessionLearningLanguageCode?.trim().toLowerCase();
  if (learn == null || learn.isEmpty) return false;
  return learn == lemmaLanguageCode.trim().toLowerCase();
}

/// Learning-script font boost applies only to single-word lemmas (`entry_kind` `word`).
bool lemmaEntryKindAllowsLearningScriptDbFontSizing(String? entryKind) {
  return entryKind?.trim().toLowerCase() == 'word';
}

String? entryKindFromLemmaJson(Map<String, dynamic>? lemma) {
  if (lemma == null) return null;
  final v = lemma['entry_kind'];
  if (v is String && v.trim().isNotEmpty) return v.trim();
  return null;
}

/// [applyDbScriptFontSizingForLemma] plus [lemmaEntryKindAllowsLearningScriptDbFontSizing].
bool applyLearningScriptDbFontSizingForLemma({
  required String lemmaLanguageCode,
  String? sessionLearningLanguageCode,
  String? entryKind,
}) {
  return applyDbScriptFontSizingForLemma(
        lemmaLanguageCode,
        sessionLearningLanguageCode,
      ) &&
      lemmaEntryKindAllowsLearningScriptDbFontSizing(entryKind);
}

/// Prefer on [Text.rich] that mixes script-scaled [TextSpan]s so each span’s
/// ascent/descent contributes to the line (Material strut can visually flatten
/// mixed sizes when both flags are true).
const TextHeightBehavior kScriptAwareRichTextHeightBehavior =
    TextHeightBehavior(
  applyHeightToFirstAscent: false,
  applyHeightToLastDescent: false,
);

/// Applies DB [Script.name] / [script.code] font multiplier to [base] for one
/// lemma script row. [disableScaling] keeps size unchanged (e.g. Tengwar).
TextStyle scriptScaledLemmaTextStyle(
  TextStyle base, {
  String? scriptName,
  String? scriptCode,
  double? learningFontSizeFromApi,
  bool disableScaling = false,
  bool applyDbScriptSizing = true,
  double fallbackFontSize = 14,
  LearningFontSizingContext? learningFontSizingContext,
}) {
  final resolved =
      base.fontSize != null ? base : base.copyWith(fontSize: fallbackFontSize);
  if (disableScaling) return resolved;
  final baseSize = resolved.fontSize ?? fallbackFontSize;
  final mult = applyDbScriptSizing
      ? learningFontSizeScaleForLemma(
          learningFontSizeFromApi: learningFontSizeFromApi,
          scriptCode: scriptCode,
          sizingContext: learningFontSizingContext,
        )
      : 1.0;
  return resolved.copyWith(fontSize: baseSize * mult);
}

/// One [TextSpan] for a phrase shown entirely in a single DB script (e.g. lesson
/// `translation` + [script_name] / [script_code]).
List<TextSpan> textSpansForSingleScriptPhrase(
  String text,
  TextStyle baseStyle, {
  String? scriptName,
  String? scriptCode,
  double? learningFontSizeFromApi,
  bool useTengwarFont = false,
  bool applyDbScriptSizing = true,
  double fallbackFontSize = 14,
  LearningFontSizingContext? learningFontSizingContext,
}) {
  final style = scriptScaledLemmaTextStyle(
    baseStyle,
    scriptName: scriptName,
    scriptCode: scriptCode,
    learningFontSizeFromApi: learningFontSizeFromApi,
    disableScaling: useTengwarFont,
    applyDbScriptSizing: applyDbScriptSizing,
    fallbackFontSize: fallbackFontSize,
    learningFontSizingContext: learningFontSizingContext,
  );
  return [TextSpan(text: text, style: style)];
}

/// One [TextSpan] per ordered lemma script row; entire row uses that row’s DB
/// script multiplier (not per Unicode grapheme).
List<TextSpan> textSpansForLemmaScriptRows(
  List<
          ({
            String text,
            String scriptName,
            String scriptCode,
            double? learningFontSize,
          })>
      rows,
  TextStyle baseStyle, {
  bool useTengwarFont = false,
  bool applyDbScriptSizing = true,
  double fallbackFontSize = 14,
  LearningFontSizingContext? learningFontSizingContext,
}) {
  if (rows.isEmpty) {
    return [TextSpan(text: '', style: baseStyle)];
  }
  return [
    for (final r in rows)
      TextSpan(
        text: r.text,
        style: scriptScaledLemmaTextStyle(
          baseStyle,
          scriptName: r.scriptName,
          scriptCode: r.scriptCode,
          learningFontSizeFromApi: r.learningFontSize,
          disableScaling: useTengwarFont,
          applyDbScriptSizing: applyDbScriptSizing,
          fallbackFontSize: fallbackFontSize,
          learningFontSizingContext: learningFontSizingContext,
        ),
      ),
  ];
}
