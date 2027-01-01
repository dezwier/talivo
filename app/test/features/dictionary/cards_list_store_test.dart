import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

Map<String, dynamic> _item(int id) => {'concept_id': id, 'kind': 'words', 'lemmas': <Object>[]};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a list written is read back, per user, subject and pair', () async {
    await CardsListStore.write(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr', items: [_item(7)]);

    expect(await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'EN', learning: ' fr'), [_item(7)]);
    expect(await CardsListStore.read(userId: 2, kind: CardKind.words, native: 'en', learning: 'fr'), isNull);
    expect(await CardsListStore.read(userId: 1, kind: CardKind.sentences, native: 'en', learning: 'fr'), isNull);
    expect(await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'en', learning: 'es'), isNull);
  });

  test('the file says what it holds', () async {
    final at = DateTime(2027, 1, 1, 9);
    await CardsListStore.write(
        userId: 1, kind: CardKind.sentences, native: 'en', learning: 'fr', items: [_item(7), _item(8)], now: at);

    expect(await ApiResponseCache.instance.getParsed('dictionary_all_sentences_en_fr', 1, (json) => json), {
      'kind': 'sentences',
      'lang_native': 'en',
      'lang_learning': 'fr',
      'fetched_at': at.toIso8601String(),
      'total': 2,
      'items': [_item(7), _item(8)],
    });
  });

  test('a file that cannot be read counts as none', () async {
    final name = CardsListStore.nameOf(CardKind.words, 'en', 'fr');
    for (final unreadable in ['[1]', '{"items": [1]}', '{"items": null, "fetched_at": "soon"}']) {
      await ApiResponseCache.instance.set(name, 1, unreadable);
      expect(await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr'), isNull);
      expect(await CardsListStore.fetchedAt(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr'), isNull);
    }
  });

  test('fetchedAt is the time of the write', () async {
    final at = DateTime(2027, 1, 1, 9, 30);
    expect(await CardsListStore.fetchedAt(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr'), isNull);
    await CardsListStore.write(
        userId: 1, kind: CardKind.words, native: 'en', learning: 'fr', items: [_item(7)], now: at);
    expect(await CardsListStore.fetchedAt(userId: 1, kind: CardKind.words, native: 'en', learning: 'fr'), at);
  });
}
