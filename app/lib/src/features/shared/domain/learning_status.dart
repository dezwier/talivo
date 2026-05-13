/// Shared constants and helpers for the learning-status filter facet.
///
/// The same four statuses and the same "all selected -> no filter" rule are
/// used by the dictionary, learn, and filter-sheet code paths. Keep this file
/// the single source of truth.
library;

/// Canonical set of learning statuses used by filter UIs and API params.
const Set<String> kAllLearningStatuses = {'new', 'due', 'practiced', 'graduated'};

/// Serialize a learning-status selection for the API.
///
/// Returns:
/// - `null` when nothing or everything is selected (no filter applied).
/// - a sorted comma-separated string of selected statuses otherwise.
String? learningStatusParam(Set<String> selected) {
  if (selected.isEmpty) return null;
  if (selected.length == kAllLearningStatuses.length &&
      selected.containsAll(kAllLearningStatuses) &&
      kAllLearningStatuses.containsAll(selected)) {
    return null;
  }
  return (selected.toList()..sort()).join(',');
}
