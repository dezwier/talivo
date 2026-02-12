import 'package:flutter/foundation.dart';

/// Tracks concept IDs that are currently being processed (created or edited).
/// Used to show a "processing" signal in the concept drawer and disable edit/delete.
class CardProcessingStore extends ChangeNotifier {
  final Set<int> _editInProgress = {};
  Set<int> _batchConceptIds = {};

  /// Whether the given concept is being processed (single-card edit or batch generation).
  bool isBeingProcessed(int conceptId) {
    return _editInProgress.contains(conceptId) || _batchConceptIds.contains(conceptId);
  }

  /// Mark a concept as being edited (e.g. post-edit lemma regen). Call removeEditInProgress when done.
  void addEditInProgress(int conceptId) {
    if (_editInProgress.add(conceptId)) notifyListeners();
  }

  void removeEditInProgress(int conceptId) {
    if (_editInProgress.remove(conceptId)) notifyListeners();
  }

  /// Set concept IDs currently in batch generation. Clear when batch completes.
  void setBatchConceptIds(Set<int> ids) {
    if (setEquals(_batchConceptIds, ids)) return;
    _batchConceptIds = Set.from(ids);
    notifyListeners();
  }

  void clearBatchConceptIds() {
    if (_batchConceptIds.isEmpty) return;
    _batchConceptIds = {};
    notifyListeners();
  }
}
