import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('latchedWith keeps POS when a same-concept refresh omits word type', () {
    const latched = DictionaryConceptChrome(
      conceptId: 1,
      topics: <Map<String, dynamic>>[
        {'name': 'A1 Vocab'},
      ],
      wordType: 'noun',
    );
    const fresh = DictionaryConceptChrome(
      conceptId: 1,
      topics: <Map<String, dynamic>>[
        {'name': 'A1 Vocab'},
      ],
    );

    expect(latched.latchedWith(fresh).wordType, 'noun');
  });

  test('latchedWith adopts an incoming POS', () {
    const latched = DictionaryConceptChrome(conceptId: 1, wordType: 'noun');
    const fresh = DictionaryConceptChrome(conceptId: 1, wordType: 'verb');

    expect(latched.latchedWith(fresh).wordType, 'verb');
  });

  test('latchedWith keeps POS even when the refresh still includes it', () {
    const latched = DictionaryConceptChrome(conceptId: 1, wordType: 'noun');
    const fresh = DictionaryConceptChrome(conceptId: 1, wordType: 'noun');

    expect(latched.latchedWith(fresh).wordType, 'noun');
  });
}
