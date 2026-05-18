import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';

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

Map<String, bool> exerciseLanguageVisibility(List<String> codes) {
  return {for (final code in codes) code: true};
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
