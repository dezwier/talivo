import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:flutter_test/flutter_test.dart';

Topic _topic(String name, {String wordType = 'words', String visibility = 'public'}) =>
    Topic(id: 1, name: name, createdByUserId: 1, wordType: wordType, visibility: visibility);

void main() {
  test('a vocab pack lists its words by their number', () {
    expect(_topic('A1.1 Vocab').cardsSortBy, 'pack');
    expect(_topic('B1.10 Vocab').cardsSortBy, 'pack');
  });

  test('sentences and user decks stay alphabetical', () {
    expect(_topic('A1.1 Sentences', wordType: 'sentences').cardsSortBy, 'alphabetical');
    expect(_topic('Kitchen').cardsSortBy, 'alphabetical');
    expect(_topic('A1.1 Vocab', visibility: 'private').cardsSortBy, 'alphabetical');
  });
}
