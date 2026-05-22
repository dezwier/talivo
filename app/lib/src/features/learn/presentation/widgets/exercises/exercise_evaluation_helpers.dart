import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/constants/visible_language_scripts.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';

void addExerciseLanguageCode(List<String> out, String? raw) {
  final normalized = raw?.trim().toLowerCase();
  if (normalized == null || normalized.isEmpty) return;
  if (!out.contains(normalized)) out.add(normalized);
}

List<String> exerciseLanguagesToShow(
  PairedDictionaryItem item, {
  String? nativeLanguage,
  String? learningLanguage,
}) {
  final n = nativeLanguage?.trim().toLowerCase();
  final l = learningLanguage?.trim().toLowerCase();

  // Match Cards tab / discovery: first visible language = back, second = front.
  if (n != null && n.isNotEmpty && l != null && l.isNotEmpty && n != l) {
    final out = <String>[];
    addExerciseLanguageCode(out, nativeLanguage);
    addExerciseLanguageCode(out, learningLanguage);
    for (final card in item.cards) {
      addExerciseLanguageCode(out, card.languageCode);
    }
    return out;
  }

  // [PairedDictionaryItem.tryFromWorkoutConcept] lists lemmas as learning, then native.
  // If profile langs are missing, the naive merge order was [learning, …], which put
  // learning on the back and collapsed the asymmetric back to a single row.
  if (item.cards.length >= 2) {
    final out = <String>[];
    addExerciseLanguageCode(out, item.cards[1].languageCode);
    addExerciseLanguageCode(out, item.cards[0].languageCode);
    for (final card in item.cards) {
      addExerciseLanguageCode(out, card.languageCode);
    }
    return out;
  }

  final out = <String>[];
  addExerciseLanguageCode(out, nativeLanguage);
  addExerciseLanguageCode(out, learningLanguage);
  for (final card in item.cards) {
    addExerciseLanguageCode(out, card.languageCode);
  }
  return out;
}

/// Lesson dictionary cards: native on back (explanation), learning on front.
///
/// Ensures at least two codes when profile languages or paired cards allow it.
List<String> lessonExerciseLanguagesToShow(
  PairedDictionaryItem item, {
  String? nativeLanguage,
  String? learningLanguage,
}) {
  final langs = exerciseLanguagesToShow(
    item,
    nativeLanguage: nativeLanguage,
    learningLanguage: learningLanguage,
  );
  if (langs.length >= 2) return langs;

  final fromProfile = <String>[];
  addExerciseLanguageCode(fromProfile, nativeLanguage);
  addExerciseLanguageCode(fromProfile, learningLanguage);
  if (fromProfile.length >= 2) return fromProfile;

  if (item.cards.length >= 2) {
    final fromCards = <String>[];
    addExerciseLanguageCode(fromCards, item.cards[1].languageCode);
    addExerciseLanguageCode(fromCards, item.cards[0].languageCode);
    if (fromCards.length >= 2) return fromCards;
  }
  return langs;
}

Map<String, bool> exerciseLanguageVisibility(List<String> codes) {
  return {for (final code in codes) code: true};
}

int? languageScriptCountFromLemmaJson(Map<String, dynamic>? lemma) {
  if (lemma == null) return null;
  final raw = lemma['language_script_count'];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String humanizeExerciseScriptCode(String scriptCode) {
  return scriptCode
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join(' ');
}

bool exerciseLanguageHasMultipleScripts({
  Map<String, dynamic>? learningLemma,
  String? languageCode,
}) {
  final count = languageScriptCountFromLemmaJson(learningLemma);
  if (count != null) {
    return count >= 2;
  }
  final code = (languageCode ??
          learningLemma?['language_code'] as String? ??
          '')
      .trim()
      .toLowerCase();
  if (code.isEmpty) return false;
  final cached = FilterSheetResourceCache.instance.peekLanguageScripts(code);
  if (cached == null) return false;
  return visibleLanguageScriptRows(cached).length >= 2;
}

String? exerciseScriptLabelFromLemma(Map<String, dynamic>? learningLemma) {
  if (learningLemma == null) return null;
  final meta = scriptMetaFromLemmaJson(learningLemma);
  final name = meta.scriptName?.trim();
  if (name != null && name.isNotEmpty) return name;
  final code = meta.scriptCode?.trim();
  if (code != null && code.isNotEmpty) return humanizeExerciseScriptCode(code);
  return null;
}

/// Script name for inline word-input labels when the learning language has 2+ scripts.
String? exerciseWordInputScriptLabel({
  Map<String, dynamic>? learningLemma,
  String? languageCode,
}) {
  if (!exerciseLanguageHasMultipleScripts(
    learningLemma: learningLemma,
    languageCode: languageCode,
  )) {
    return null;
  }
  return exerciseScriptLabelFromLemma(learningLemma);
}

/// Typography for inline script labels beside cloze word inputs.
TextStyle? exerciseInlineScriptLabelStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.58),
    fontWeight: FontWeight.w400,
  );
}

/// Small script name shown beside cloze word inputs (multi-script languages).
Widget buildExerciseInlineScriptLabel(BuildContext context, String label) {
  return Padding(
    padding: const EdgeInsets.only(left: 8),
    child: Text(
      label,
      style: exerciseInlineScriptLabelStyle(context),
    ),
  );
}

/// Primary Enter action for cloze exercises: enabled uses [ColorScheme.primary];
/// disabled stays opaque with a muted primary read (not Material's transparent overlay).
ButtonStyle exerciseEnterButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    visualDensity: VisualDensity.compact,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
    minimumSize: const Size(0, 48),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
    ),
    backgroundColor: scheme.primary,
    foregroundColor: scheme.onPrimary,
    disabledBackgroundColor: Color.lerp(
      scheme.primary,
      scheme.surfaceContainerHighest,
      0.68,
    )!,
    disabledForegroundColor: Color.lerp(
      scheme.onPrimary,
      scheme.onSurfaceVariant,
      0.62,
    )!,
  );
}

DictionaryItemEvaluationLayout exerciseEvaluationLayoutForEntryKind(
    String? entryKind) {
  if (entryKind == 'word') return DictionaryItemEvaluationLayout.sideBySide;
  return DictionaryItemEvaluationLayout.stacked;
}

/// Final outcome for cloze-style exercises (free cloze, close, etc.).
ExerciseOutcome resolveClozeExerciseOutcome({
  required bool markAsCorrectOverride,
  required bool wasSkipped,
  required bool hasRedLetters,
  required bool hintUsed,
}) {
  if (markAsCorrectOverride) return ExerciseOutcome.succeeded;
  if (wasSkipped || hasRedLetters) return ExerciseOutcome.failed;
  if (hintUsed) return ExerciseOutcome.neededHints;
  return ExerciseOutcome.succeeded;
}

/// Whether the evaluated answer should render as incorrect in the UI.
bool isClozeEffectiveFailureAttempt({
  required bool markAsCorrectOverride,
  required bool wasSkipped,
  required bool hasRedLetters,
}) {
  return (wasSkipped || hasRedLetters) && !markAsCorrectOverride;
}
