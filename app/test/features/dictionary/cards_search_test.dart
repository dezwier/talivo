import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/domain/cards_search.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

PairedDictionaryItem _card(int id, {required String native, required String learning}) => PairedDictionaryItem(
      conceptId: id,
      cards: [
        DictionaryCard(id: id * 10, conceptId: id, languageCode: 'en', translation: native),
        DictionaryCard(id: id * 10 + 1, conceptId: id, languageCode: 'fr', translation: learning),
      ],
    );

void main() {
  final items = [_card(1, native: 'the dog', learning: 'le chien'), _card(2, native: 'cat', learning: 'le chat')];
  List<int> found(String query) => [for (final item in searchCards(items, query)) item.conceptId];

  test('search finds a card by a word in either language, whatever the case', () {
    expect(found('CHIEN'), [1]);
    expect(found(' cat '), [2]);
    expect(found('le ch'), [1, 2]);
    expect(found('zebra'), isEmpty);
  });

  test('every word of the query must be on the card, in any order and language', () {
    expect(found('chien  le'), [1]);
    expect(found('dog chien'), [1]);
    expect(found('dog chat'), isEmpty);
  });

  test('an empty query finds all', () {
    expect(searchCards(items, ''), items);
    expect(searchCards(items, '  '), items);
  });
}
