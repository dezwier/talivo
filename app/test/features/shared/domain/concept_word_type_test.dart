import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

void main() {
  test('wordTypesParam returns null when all or none selected', () {
    expect(wordTypesParam(<String>{}), isNull);
    expect(wordTypesParam(Set<String>.from(kAllConceptWordTypes)), isNull);
  });

  test('wordTypesParam serializes a subset', () {
    expect(wordTypesParam({'verb', 'noun'}), 'noun,verb');
  });

  test('effectiveWordTypesParam omits POS for sentences', () {
    expect(
      effectiveWordTypesParam(
        selectedWordTypes: {'noun'},
        kind: CardKind.sentences,
      ),
      isNull,
    );
    expect(
      effectiveWordTypesParam(
        selectedWordTypes: {'noun'},
        kind: CardKind.words,
      ),
      'noun',
    );
  });

  test('conceptWordTypeLabel title-cases ingest keys', () {
    expect(conceptWordTypeLabel('noun'), 'Noun');
    expect(conceptWordTypeLabel('modal verb'), 'Modal Verb');
    expect(conceptWordTypeLabel(null), '');
  });

  test('Topic.fromJson treats names ending with Vocab as words decks', () {
    final topic = Topic.fromJson({
      'id': 7,
      'name': 'A1 Vocab',
      'created_by_user_id': 1,
    });
    expect(topic.wordType, 'words');
  });
}
