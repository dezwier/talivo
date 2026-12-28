/// Shared constants and helpers for the concept POS (word type) filter facet.
library;

import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Canonical POS values stored on `concept.word_type`.
const Set<String> kAllConceptWordTypes = {
  'noun',
  'verb',
  'adjective',
  'adverb',
  'preposition',
  'conjunction',
  'determiner',
  'pronoun',
  'exclamation',
  'number',
  'modal verb',
  'auxiliary verb',
  'infinitive marker',
};

const List<String> kConceptWordTypeKeys = [
  'noun',
  'verb',
  'adjective',
  'adverb',
  'preposition',
  'conjunction',
  'determiner',
  'pronoun',
  'exclamation',
  'number',
  'modal verb',
  'auxiliary verb',
  'infinitive marker',
];

const Map<String, String> kConceptWordTypeLabels = {
  'noun': 'Noun',
  'verb': 'Verb',
  'adjective': 'Adjective',
  'adverb': 'Adverb',
  'preposition': 'Preposition',
  'conjunction': 'Conjunction',
  'determiner': 'Determiner',
  'pronoun': 'Pronoun',
  'exclamation': 'Exclamation',
  'number': 'Number',
  'modal verb': 'Modal Verb',
  'auxiliary verb': 'Auxiliary Verb',
  'infinitive marker': 'Infinitive Marker',
};

/// Human-readable POS label for card chrome and filter chips.
String conceptWordTypeLabel(String? wordType) {
  final key = wordType?.trim().toLowerCase() ?? '';
  if (key.isEmpty) return '';
  return kConceptWordTypeLabels[key] ?? _titleCasePos(key);
}

String _titleCasePos(String value) {
  return value.split(RegExp(r'\s+')).map((part) {
    if (part.isEmpty) return part;
    return '${part[0].toUpperCase()}${part.substring(1)}';
  }).join(' ');
}

/// Serialize a POS selection for the API.
///
/// Returns:
/// - `null` when nothing or everything is selected (no filter applied).
/// - a sorted comma-separated string of selected POS values otherwise.
String? wordTypesParam(Set<String> selected) {
  if (selected.isEmpty) return null;
  if (selected.length == kAllConceptWordTypes.length &&
      selected.containsAll(kAllConceptWordTypes) &&
      kAllConceptWordTypes.containsAll(selected)) {
    return null;
  }
  return (selected.toList()..sort()).join(',');
}

/// The POS filter of a list of [kind]; sentences have none.
String? effectiveWordTypesParam({
  required Set<String> selectedWordTypes,
  required CardKind kind,
}) {
  if (kind != CardKind.words) return null;
  return wordTypesParam(selectedWordTypes);
}
