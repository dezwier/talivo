/// Shared constants and helpers for the words/sentences filter facet.
///
/// The same two kinds and the same "all selected -> no filter" rule are used
/// by the dictionary, learn, and filter-sheet code paths. Keep this file the
/// single source of truth.
library;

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
