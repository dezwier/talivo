import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

/// What one card list does when a card of its kind is being made.
class PendingCardsListCallbacks {
  const PendingCardsListCallbacks({
    required this.onConceptReady,
    required this.onConceptPartialUpdate,
    required this.onRegisterPendingChrome,
    required this.onCardsMoved,
  });

  final Future<void> Function(int conceptId) onConceptReady;
  final Future<void> Function(int conceptId) onConceptPartialUpdate;
  final void Function(DictionaryConceptChrome chrome) onRegisterPendingChrome;

  /// Cards went from one kind to the other: the list loads again.
  final Future<void> Function() onCardsMoved;
}

/// Connects Create flow to Dictionary list for optimistic cards: the Words list hears of
/// words, the Phrases list of sentences.
class PendingCardsRefreshBridge extends ChangeNotifier {
  PendingCardsRefreshBridge(this._store);

  final CardProcessingStore _store;
  final Map<CardKind, PendingCardsListCallbacks> _lists = {};

  void attach(CardKind kind, PendingCardsListCallbacks callbacks) => _lists[kind] = callbacks;

  /// Ends [attach]; no-op when another list of [kind] has attached since.
  void detach(CardKind kind, PendingCardsListCallbacks callbacks) {
    if (identical(_lists[kind], callbacks)) _lists.remove(kind);
  }

  /// Without a list of [kind] the card is done all the same: it must not stay "being processed".
  Future<void> notifyConceptReady(CardKind kind, int conceptId) async {
    final list = _lists[kind];
    if (list == null) return _store.completeGeneration(conceptId);
    await list.onConceptReady(conceptId);
  }

  Future<void> notifyConceptPartialUpdate(CardKind kind, int conceptId) async =>
      _lists[kind]?.onConceptPartialUpdate(conceptId);

  /// Cards moved between the kinds, which either list may hear of. The store forgets them: it
  /// would keep them pinned or pending in the list they left.
  Future<void> notifyCardsMoved(List<int> conceptIds) async {
    conceptIds.forEach(_store.forgetConcept);
    await Future.wait([for (final list in _lists.values) list.onCardsMoved()]);
  }

  /// A card was made. Its words come later, perhaps after the app is closed: the kept lists are due
  /// from now on.
  void notifyRegisterPendingChrome(DictionaryConceptChrome chrome) {
    if (chrome.userId case final userId?) unawaited(CardsListStore.markDue(userId));
    _lists[chrome.kind]?.onRegisterPendingChrome(chrome);
  }
}
