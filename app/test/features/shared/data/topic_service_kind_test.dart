import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import '../../../support/mock_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  test('own decks are asked for by kind, or both kinds without one', () async {
    // At the same time: one kind's request does not answer for the other.
    await Future.wait([
      TopicService.getTopics(onlyOwn: true, kind: CardKind.words),
      TopicService.getTopics(onlyOwn: true, kind: CardKind.sentences),
      TopicService.getTopics(onlyOwn: true),
    ]);
    expect(
      api.requests.map((r) => r.url.queryParameters['word_type']),
      unorderedEquals(['words', 'sentences', null]),
    );
    expect(api.requests.every((r) => r.url.queryParameters['only_own'] == 'true'), isTrue);
  });

  test('a page of your decks is asked for by kind', () async {
    await TopicService.getYourTopicIslandsPage(limit: 10, offset: 0, kind: CardKind.sentences);
    await TopicService.getYourTopicIslandsPage(limit: 10, offset: 0);
    expect(api.requests.map((r) => r.url.queryParameters['word_type']), ['sentences', null]);
  });
}
