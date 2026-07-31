import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

export 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart'
    show PendingCardSnapshot;

/// Tracks concept IDs that are currently being processed (created or edited).
/// Holds stable [DictionaryConceptChrome] for optimistic create rows.
class CardProcessingStore extends ChangeNotifier {
  static const Duration recentTouchPinDuration = Duration(minutes: 3);

  final Set<int> _editInProgress = {};
  final Set<int> _refreshingAfterGeneration = {};
  Set<int> _batchConceptIds = {};
  int? _currentlyGeneratingConceptId;

  /// Newest-first pending creations.
  final List<int> _pendingOrder = [];
  final Map<int, PendingCardSnapshot> _pendingSnapshots = {};
  final Map<int, DictionaryConceptChrome> _chromeByConceptId = {};
  final Map<int, PairedDictionaryItem> _lemmaPayloadByConceptId = {};
  final Map<int, DateTime> _recentlyTouched = {};
  /// Edited/generated in place on the cards list; promoted to [_recentlyTouched] on pull-to-refresh.
  final Set<int> _awaitingRefreshPin = {};

  List<int> get pendingConceptIds => List.unmodifiable(_pendingOrder);

  bool isBeingProcessed(int conceptId) {
    return _editInProgress.contains(conceptId) ||
        _batchConceptIds.contains(conceptId) ||
        conceptId == _currentlyGeneratingConceptId ||
        _pendingSnapshots.containsKey(conceptId) ||
        _refreshingAfterGeneration.contains(conceptId);
  }

  bool isPendingPlaceholder(int conceptId) =>
      _pendingSnapshots.containsKey(conceptId);

  DictionaryConceptChrome? chromeFor(int conceptId) =>
      _chromeByConceptId[conceptId];

  PairedDictionaryItem? lemmaPayloadFor(int conceptId) =>
      _lemmaPayloadByConceptId[conceptId];

  /// Last known full row (lemmas) for a pinned concept; survives dictionary reload.
  void setLemmaPayload(int conceptId, PairedDictionaryItem item) {
    if (conceptId <= 0 || item.cards.isEmpty) return;
    final existing = _lemmaPayloadByConceptId[conceptId];
    if (existing == item) return;
    _lemmaPayloadByConceptId[conceptId] = item;
    notifyListeners();
  }

  DateTime? touchedAtFor(int conceptId) => _recentlyTouched[conceptId];

  /// Concept IDs touched within [recentTouchPinDuration], newest first.
  List<int> get recentlyTouchedConceptIdsNewestFirst {
    final now = DateTime.now();
    final entries = _recentlyTouched.entries
        .where((e) => now.difference(e.value) <= recentTouchPinDuration)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.map((e) => e.key).toList();
  }

  /// Rows to re-insert after a dictionary tab reload clears [pairedItems].
  List<PairedDictionaryItem> rowsToPreserveOnDictionaryReload() {
    final rows = <PairedDictionaryItem>[];
    final seen = <int>{};
    for (final id in recentlyTouchedConceptIdsNewestFirst) {
      if (!seen.add(id)) continue;
      final chrome = _chromeByConceptId[id];
      if (chrome != null) {
        rows.add(chrome.toPairedItem());
      }
    }
    return rows;
  }

  bool isRecentlyTouched(int conceptId) {
    final touched = _recentlyTouched[conceptId];
    if (touched == null) return false;
    return DateTime.now().difference(touched) <= recentTouchPinDuration;
  }

  int? get currentlyGeneratingConceptId => _currentlyGeneratingConceptId;

  void setCurrentlyGeneratingConceptId(int? id) {
    if (_currentlyGeneratingConceptId == id) return;
    _currentlyGeneratingConceptId = id;
    notifyListeners();
  }

  void addEditInProgress(int conceptId) {
    if (_editInProgress.add(conceptId)) notifyListeners();
  }

  void removeEditInProgress(int conceptId) {
    if (_editInProgress.remove(conceptId)) notifyListeners();
  }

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

  void registerPendingCreation(
    PendingCardSnapshot snapshot, {
    Uint8List? localImageBytes,
  }) {
    final id = snapshot.conceptId;
    _pendingOrder.remove(id);
    _pendingOrder.insert(0, id);
    _pendingSnapshots[id] = snapshot;
    if (localImageBytes != null) {
      ConceptImageCache.warmLocalImageForConcept(id, localImageBytes);
    }
    _chromeByConceptId[id] = DictionaryConceptChrome.fromSnapshot(
      snapshot,
      hasLocalImage: localImageBytes != null,
    );
    _recentlyTouched[id] = snapshot.touchedAt;
    addEditInProgress(id);
    notifyListeners();
  }

  void beginRefreshingConcept(int conceptId) {
    if (_refreshingAfterGeneration.add(conceptId)) notifyListeners();
  }

  void endRefreshingConcept(int conceptId) {
    if (_refreshingAfterGeneration.remove(conceptId)) notifyListeners();
  }

  void completeGeneration(int conceptId) {
    _pendingOrder.remove(conceptId);
    _pendingSnapshots.remove(conceptId);
    _refreshingAfterGeneration.remove(conceptId);
    _recentlyTouched[conceptId] = DateTime.now();
    removeEditInProgress(conceptId);
    notifyListeners();
  }

  PendingCardSnapshot? snapshotFor(int conceptId) =>
      _pendingSnapshots[conceptId];

  /// Row for list display: stable chrome + optional lemma cards from [serverItem].
  PairedDictionaryItem pairedItemForDisplay({
    required int conceptId,
    PairedDictionaryItem? serverItem,
  }) {
    final chrome = _chromeByConceptId[conceptId];
    if (chrome == null) {
      return serverItem ??
          _lemmaPayloadByConceptId[conceptId] ??
          PairedDictionaryItem(conceptId: conceptId, cards: const []);
    }
    final base = chrome.toPairedItem();
    final cached = _lemmaPayloadByConceptId[conceptId];
    PairedDictionaryItem? lemmaSource = serverItem;
    if (cached != null && cached.cards.isNotEmpty) {
      if (lemmaSource == null || lemmaSource.cards.isEmpty) {
        lemmaSource = cached;
      }
    }
    if (lemmaSource != null && lemmaSource.cards.isNotEmpty) {
      return base
          .withLemmaPayloadFrom(lemmaSource)
          .mergeConceptMetadataFrom(lemmaSource);
    }
    if (lemmaSource != null) {
      return base.mergeConceptMetadataFrom(lemmaSource);
    }
    return base;
  }

  void markRecentlyTouched(int conceptId) {
    _recentlyTouched[conceptId] = DateTime.now();
    _awaitingRefreshPin.remove(conceptId);
    notifyListeners();
  }

  /// Records an in-place edit/generate on the cards screen without reordering the list.
  void recordInPlaceActivity(int conceptId) {
    if (conceptId <= 0) return;
    _awaitingRefreshPin.add(conceptId);
  }

  /// Promotes in-place activity to the 3-minute top pin (call on pull-to-refresh).
  void promoteAwaitingRefreshPins() {
    if (_awaitingRefreshPin.isEmpty) return;
    final now = DateTime.now();
    for (final id in _awaitingRefreshPin) {
      _recentlyTouched[id] = now;
    }
    _awaitingRefreshPin.clear();
    notifyListeners();
  }

  /// Clears all in-memory create/edit state (call on logout / account switch).
  void clearAll() {
    final hadState = _editInProgress.isNotEmpty ||
        _refreshingAfterGeneration.isNotEmpty ||
        _batchConceptIds.isNotEmpty ||
        _currentlyGeneratingConceptId != null ||
        _pendingOrder.isNotEmpty ||
        _pendingSnapshots.isNotEmpty ||
        _chromeByConceptId.isNotEmpty ||
        _lemmaPayloadByConceptId.isNotEmpty ||
        _recentlyTouched.isNotEmpty ||
        _awaitingRefreshPin.isNotEmpty;
    _editInProgress.clear();
    _refreshingAfterGeneration.clear();
    _batchConceptIds = {};
    _currentlyGeneratingConceptId = null;
    _pendingOrder.clear();
    _pendingSnapshots.clear();
    _chromeByConceptId.clear();
    _lemmaPayloadByConceptId.clear();
    _recentlyTouched.clear();
    _awaitingRefreshPin.clear();
    if (hadState) notifyListeners();
  }

  /// Clears pin/processing state so a deleted concept cannot reappear from cache.
  void forgetConcept(int conceptId) {
    var changed = false;
    if (_awaitingRefreshPin.remove(conceptId)) changed = true;
    if (_recentlyTouched.remove(conceptId) != null) changed = true;
    if (_chromeByConceptId.remove(conceptId) != null) changed = true;
    if (_lemmaPayloadByConceptId.remove(conceptId) != null) changed = true;
    if (_pendingSnapshots.remove(conceptId) != null) changed = true;
    if (_pendingOrder.remove(conceptId)) changed = true;
    if (_editInProgress.remove(conceptId)) changed = true;
    if (_refreshingAfterGeneration.remove(conceptId)) changed = true;
    if (_batchConceptIds.remove(conceptId)) changed = true;
    if (_currentlyGeneratingConceptId == conceptId) {
      _currentlyGeneratingConceptId = null;
      changed = true;
    }
    if (changed) notifyListeners();
  }
}
