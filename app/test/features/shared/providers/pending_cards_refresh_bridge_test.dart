import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';

void main() {
  PendingCardsListCallbacks callbacks(List<String> log, String name) => PendingCardsListCallbacks(
        onConceptReady: (id) async => log.add('$name ready $id'),
        onConceptPartialUpdate: (id) async => log.add('$name partial $id'),
        onRegisterPendingChrome: (chrome) => log.add('$name chrome ${chrome.conceptId}'),
      );

  test('each list hears of the cards of its own kind only', () async {
    final log = <String>[];
    final bridge = PendingCardsRefreshBridge()
      ..attach(CardKind.words, callbacks(log, 'words'))
      ..attach(CardKind.sentences, callbacks(log, 'sentences'));

    await bridge.notifyConceptPartialUpdate(CardKind.words, 1);
    await bridge.notifyConceptReady(CardKind.sentences, 2);
    expect(log, ['words partial 1', 'sentences ready 2']);
  });

  test('a list that goes does not take away the callbacks of the one that replaced it', () async {
    final log = <String>[];
    final old = callbacks(log, 'old');
    final bridge = PendingCardsRefreshBridge()
      ..attach(CardKind.words, old)
      ..attach(CardKind.words, callbacks(log, 'new'))
      ..detach(CardKind.words, old);

    await bridge.notifyConceptReady(CardKind.words, 1);
    expect(log, ['new ready 1']);
  });
}
