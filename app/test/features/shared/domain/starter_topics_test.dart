import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/starter_topics.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:flutter_test/flutter_test.dart';

Topic _topic(int id, String name) => Topic.fromJson({'id': id, 'name': name, 'created_by_user_id': 1});

void main() {
  test('a new language starts on the A1.1 deck only', () {
    final topics = [_topic(1, 'A1.1 Vocab'), _topic(2, 'A1.2 Vocab'), _topic(3, 'History')];
    expect(starterTopicIds(topics, {1, 2, 3}, CardKind.words), {1});
  });

  test('without A1.1 among the candidates every candidate stays', () {
    final topics = [_topic(1, 'A1.1 Vocab'), _topic(2, 'A1.2 Vocab'), _topic(3, 'History')];
    expect(starterTopicIds(topics, {2, 3}, CardKind.words), {2, 3});
  });

  test('A1.10 is not A1.1', () {
    expect(starterTopicIds([_topic(1, 'A1.10 Vocab'), _topic(2, 'Music')], {1, 2}, CardKind.words), {1, 2});
  });

  test('Phrases starts on every deck, also with an A1.1 one', () {
    final topics = [_topic(1, 'A1.1 Phrases'), _topic(2, 'Travel')];
    expect(starterTopicIds(topics, {1, 2}, CardKind.sentences), {1, 2});
  });
}
