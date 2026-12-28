import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

void main() {
  test('each kind has its API value and its study mode', () {
    expect(CardKind.words.apiValue, 'words');
    expect(CardKind.sentences.apiValue, 'sentences');
    expect(CardKind.words.mode, StudyMode.vocabulary);
    expect(CardKind.sentences.mode, StudyMode.phrases);
  });

  test('an unknown or missing API kind reads as sentences', () {
    expect(CardKind.fromApi('words'), CardKind.words);
    expect(CardKind.fromApi('sentences'), CardKind.sentences);
    expect(CardKind.fromApi('rules'), CardKind.sentences);
    expect(CardKind.fromApi(null), CardKind.sentences);
  });

  test('Phrases is its own mode and subject, between Words and Rules', () {
    expect(StudyMode.values,
        [StudyMode.symbols, StudyMode.vocabulary, StudyMode.phrases, StudyMode.theory]);
    expect(StudyMode.phrases.subject, 'phrases');
    expect(StudyMode.fromSubject('phrases'), StudyMode.phrases);
    expect(StudyMode.fromName('phrases'), StudyMode.phrases);
    expect(StudyMode.vocabulary.cardKind, CardKind.words);
    expect(StudyMode.phrases.cardKind, CardKind.sentences);
    expect(StudyMode.symbols.cardKind, isNull);
    expect(StudyMode.theory.cardKind, isNull);
  });

  test('cardKindsParam returns null when all or none selected', () {
    expect(cardKindsParam(<String>{}), isNull);
    expect(cardKindsParam(Set<String>.from(kAllCardKinds)), isNull);
  });

  test('cardKindsParam serializes a subset', () {
    expect(cardKindsParam({'words'}), 'words');
    expect(cardKindsParam({'sentences', 'words'}), isNull);
    expect(cardKindsParam({'sentences'}), 'sentences');
  });
}
