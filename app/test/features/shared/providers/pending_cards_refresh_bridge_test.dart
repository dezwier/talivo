import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';

void main() {
  PendingCardsListCallbacks callbacks(List<String> log, String name) => PendingCardsListCallbacks(
        onConceptReady: (id) async => log.add('$name ready $id'),
        onConceptPartialUpdate: (id) async => log.add('$name partial $id'),
        onRegisterPendingChrome: (chrome) => log.add('$name chrome ${chrome.conceptId}'),
        onCardsMoved: () async => log.add('$name moved'),
      );

  test('each list hears of the cards of its own kind only', () async {
    final log = <String>[];
    final bridge = PendingCardsRefreshBridge(CardProcessingStore())
      ..attach(CardKind.words, callbacks(log, 'words'))
      ..attach(CardKind.sentences, callbacks(log, 'sentences'));

    await bridge.notifyConceptPartialUpdate(CardKind.words, 1);
    await bridge.notifyConceptReady(CardKind.sentences, 2);
    expect(log, ['words partial 1', 'sentences ready 2']);
  });

  test('a list that goes does not take away the callbacks of the one that replaced it', () async {
    final log = <String>[];
    final old = callbacks(log, 'old');
    final bridge = PendingCardsRefreshBridge(CardProcessingStore())
      ..attach(CardKind.words, old)
      ..attach(CardKind.words, callbacks(log, 'new'))
      ..detach(CardKind.words, old);

    await bridge.notifyConceptReady(CardKind.words, 1);
    expect(log, ['new ready 1']);
  });

  CardProcessingStore storeWithPendingWord() => CardProcessingStore()
    ..registerPendingCreation(PendingCardSnapshot(
      conceptId: 99,
      userId: 7,
      kind: CardKind.words,
      conceptTerm: 'cane',
      languagesToShow: const ['en', 'it'],
    ));

  test('a finished card stops being processed when no list of its kind is attached', () async {
    final log = <String>[];
    final store = storeWithPendingWord();
    final bridge = PendingCardsRefreshBridge(store)..attach(CardKind.sentences, callbacks(log, 'sentences'));

    await bridge.notifyConceptReady(CardKind.words, 99);

    expect(store.isBeingProcessed(99), isFalse);
    expect(log, isEmpty);
  });

  test('with a list of its kind attached, the list completes the card', () async {
    final log = <String>[];
    final store = storeWithPendingWord();
    final bridge = PendingCardsRefreshBridge(store)..attach(CardKind.words, callbacks(log, 'words'));

    await bridge.notifyConceptReady(CardKind.words, 99);

    expect(log, ['words ready 99']);
    expect(store.isBeingProcessed(99), isTrue, reason: 'the list finalizes after refreshing the row');
  });

  test('moved cards are forgotten and both lists load again', () async {
    final log = <String>[];
    final store = storeWithPendingWord();
    final bridge = PendingCardsRefreshBridge(store)
      ..attach(CardKind.words, callbacks(log, 'words'))
      ..attach(CardKind.sentences, callbacks(log, 'sentences'));

    await bridge.notifyCardsMoved([99]);

    expect(store.pendingConceptIdsOf(CardKind.words), isEmpty);
    expect(store.chromeFor(99), isNull, reason: 'the old list must not pin it');
    expect(log, ['words moved', 'sentences moved']);
  });
}
