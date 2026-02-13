import 'package:flutter/foundation.dart';

/// Tracks concept IDs that are currently being processed (created or edited).
/// Used to show a "processing" signal in the concept drawer and disable edit/delete.
class CardProcessingStore extends ChangeNotifier {
  final Set<int> _editInProgress = {};
  Set<int> _batchConceptIds = {};
  int? _currentlyGeneratingConceptId;

  /// Whether the given concept is being processed (single-card edit or batch generation).
  /// For batch lemma generation, only the concept currently being generated is considered "processed".
  bool isBeingProcessed(int conceptId) {
    return _editInProgress.contains(conceptId) ||
        _batchConceptIds.contains(conceptId) ||
        conceptId == _currentlyGeneratingConceptId;
  }

  /// Concept ID for which lemmas are currently being generated (only this card shows the banner).
  int? get currentlyGeneratingConceptId => _currentlyGeneratingConceptId;

  /// Set the single concept currently being generated. Only this concept's drawer shows the status banner.
  void setCurrentlyGeneratingConceptId(int? id) {
    if (_currentlyGeneratingConceptId == id) return;
    _currentlyGeneratingConceptId = id;
    notifyListeners();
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
