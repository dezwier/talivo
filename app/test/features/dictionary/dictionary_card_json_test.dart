import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';

void main() {
  test('an older server or cached JSON with grammar_tags still parses', () {
    final card = DictionaryCard.fromJson({
      'id': 1,
      'concept_id': 2,
      'language_code': 'nl',
      'translation': 'huis',
      'grammar_tags': [
        {'grammar_catalog_id': 3, 'title': 'Articles'},
      ],
    });
    expect(card.translation, 'huis');
  });
}
