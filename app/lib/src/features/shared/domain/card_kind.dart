/// Shared constants and helpers for the words/sentences filter facet.
///
/// The same two kinds and the same "all selected -> no filter" rule are used
/// by the dictionary, learn, and filter-sheet code paths. Keep this file the
/// single source of truth.
library;

import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// Where a card or deck lives: under Words or under Phrases.
enum CardKind {
  words,
  sentences;

  /// What the API calls the kind (`kind`, `card_kinds`, a topic's `word_type`).
  String get apiValue => switch (this) {
        CardKind.words => 'words',
        CardKind.sentences => 'sentences',
      };

  /// The kind of an API value; sentences for anything unknown.
  static CardKind fromApi(String? value) => value == CardKind.words.apiValue ? CardKind.words : CardKind.sentences;

  /// Ends a device key that Words and Phrases each have: Words keeps the keys from before Phrases.
  String get storageSuffix => switch (this) {
        CardKind.words => '',
        CardKind.sentences => '_sentences',
      };

  /// The study mode that shows cards of this kind.
  StudyMode get mode => switch (this) {
        CardKind.words => StudyMode.vocabulary,
        CardKind.sentences => StudyMode.phrases,
      };
}

/// Canonical set of card kinds used by filter UIs and API params.
const Set<String> kAllCardKinds = {'words', 'sentences'};

/// Serialize a card-kind selection for the API.
///
/// Returns:
/// - `null` when nothing or everything is selected (no filter applied).
/// - a sorted comma-separated string of selected kinds otherwise.
String? cardKindsParam(Set<String> selected) {
  if (selected.isEmpty) return null;
  if (selected.length == kAllCardKinds.length &&
      selected.containsAll(kAllCardKinds) &&
      kAllCardKinds.containsAll(selected)) {
    return null;
  }
  return (selected.toList()..sort()).join(',');
}
