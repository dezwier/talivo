import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';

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
