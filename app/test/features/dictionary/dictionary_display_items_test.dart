import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_display_items.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

void main() {
  test('recently touched concepts appear before server sort order', () {
    final store = CardProcessingStore();
    final server = [
      PairedDictionaryItem(conceptId: 1, conceptTerm: 'A'),
      PairedDictionaryItem(conceptId: 2, conceptTerm: 'B'),
      PairedDictionaryItem(conceptId: 3, conceptTerm: 'C'),
    ];
    store.markRecentlyTouched(3);

    final display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );

    expect(display.map((e) => e.conceptId).toList(), [3, 1, 2]);
  });

  test('pending concepts precede other recently touched', () {
    final store = CardProcessingStore();
    store.registerPendingCreation(
      PendingCardSnapshot(
        conceptId: 99,
        conceptTerm: 'pending',
        languagesToShow: const ['en'],
      ),
    );
    store.markRecentlyTouched(2);
    final server = [
      PairedDictionaryItem(conceptId: 1, conceptTerm: 'A'),
      PairedDictionaryItem(conceptId: 2, conceptTerm: 'B'),
    ];

    final display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );

    expect(display.first.conceptId, 99);
    expect(display[1].conceptId, 2);
  });

  test('recently touched concept omitted when not in filtered server list', () {
    final store = CardProcessingStore();
    store.registerPendingCreation(
      PendingCardSnapshot(
        conceptId: 42,
        conceptTerm: 'chrome term',
        languagesToShow: const ['en'],
      ),
    );
    store.completeGeneration(42);
    store.setLemmaPayload(
      42,
      PairedDictionaryItem(
        conceptId: 42,
        cards: [
          DictionaryCard(
            id: 1,
            conceptId: 42,
            languageCode: 'en',
            translation: 'hello',
            description: 'greeting',
          ),
        ],
      ),
    );
    store.markRecentlyTouched(42);

    final display = buildDictionaryDisplayItems(
      serverItems: [
        PairedDictionaryItem(conceptId: 1, conceptTerm: 'other'),
      ],
      processingStore: store,
      kind: CardKind.sentences,
    );

    expect(display.map((e) => e.conceptId).toList(), [1]);
  });

  test('recently touched concept pinned when present in filtered server list', () {
    final store = CardProcessingStore();
    store.markRecentlyTouched(42);
    final server = [
      PairedDictionaryItem(conceptId: 1, conceptTerm: 'other'),
      PairedDictionaryItem(
        conceptId: 42,
        conceptTerm: 'chrome term',
        cards: [
          DictionaryCard(
            id: 1,
            conceptId: 42,
            languageCode: 'en',
            translation: 'hello',
            description: 'greeting',
          ),
        ],
      ),
    ];

    final display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );

    expect(display.first.conceptId, 42);
    expect(display.first.cards.single.translation, 'hello');
  });

  test('pinned row picks up edited concept source and photo date from server', () {
    final store = CardProcessingStore();
    store.registerPendingCreation(
      PendingCardSnapshot(
        conceptId: 42,
        conceptTerm: 'term',
        conceptAttribution: 'old source',
        languagesToShow: const ['en'],
      ),
    );
    store.completeGeneration(42);
    store.markRecentlyTouched(42);

    final server = [
      PairedDictionaryItem(
        conceptId: 42,
        conceptTerm: 'term',
        conceptAttribution: 'new source',
        photoCreatedAt: DateTime(2024, 3, 15),
        cards: [
          DictionaryCard(
            id: 1,
            conceptId: 42,
            languageCode: 'en',
            translation: 'hello',
          ),
        ],
      ),
    ];

    final display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );

    expect(display.first.conceptAttribution, 'new source');
    expect(display.first.photoCreatedAt, DateTime(2024, 3, 15));
  });

  test('in-place activity does not reorder until promoted on refresh', () {
    final store = CardProcessingStore();
    final server = [
      PairedDictionaryItem(conceptId: 1, conceptTerm: 'A'),
      PairedDictionaryItem(conceptId: 2, conceptTerm: 'B'),
      PairedDictionaryItem(conceptId: 3, conceptTerm: 'C'),
    ];
    store.recordInPlaceActivity(3);

    var display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );
    expect(display.map((e) => e.conceptId).toList(), [1, 2, 3]);

    store.promoteAwaitingRefreshPins();
    display = buildDictionaryDisplayItems(
      serverItems: server,
      processingStore: store,
      kind: CardKind.sentences,
    );
    expect(display.map((e) => e.conceptId).toList(), [3, 1, 2]);
  });

  test('forgetConcept removes pin so deleted card does not reappear', () {
    final store = CardProcessingStore();
    store.registerPendingCreation(
      PendingCardSnapshot(
        conceptId: 77,
        conceptTerm: 'gone',
        languagesToShow: const ['en'],
      ),
    );
    store.completeGeneration(77);
    store.markRecentlyTouched(77);

    store.forgetConcept(77);

    final display = buildDictionaryDisplayItems(
      serverItems: const [],
      processingStore: store,
      kind: CardKind.sentences,
    );
    expect(display, isEmpty);
  });

  test('a card being made shows in the list of its own kind only', () {
    final store = CardProcessingStore();
    store.registerPendingCreation(
      PendingCardSnapshot(
        conceptId: 99,
        kind: CardKind.words,
        conceptTerm: 'pending',
        languagesToShow: const ['en'],
      ),
    );
    List<int> shown(CardKind kind) => [
          for (final item in buildDictionaryDisplayItems(serverItems: const [], processingStore: store, kind: kind))
            item.conceptId,
        ];

    expect(shown(CardKind.words), [99]);
    expect(shown(CardKind.sentences), isEmpty);
  });
}
