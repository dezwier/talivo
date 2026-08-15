import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_decks_browser_cache.dart';

Topic _topic(int id) {
  return Topic(
    id: id,
    name: 'Deck $id',
    createdByUserId: id,
  );
}

void main() {
  tearDown(TopicDecksBrowserCache.clear);

  test('private cache is not ready for a different user', () {
    TopicDecksBrowserCache.privateOwnerUserId = 1;
    TopicDecksBrowserCache.privateDecks = [_topic(10)];
    TopicDecksBrowserCache.privateTotal = 1;
    TopicDecksBrowserCache.privateOffset = 1;
    TopicDecksBrowserCache.hasMorePrivate = false;

    expect(TopicDecksBrowserCache.privateReadyFor(1), isTrue);
    expect(TopicDecksBrowserCache.privateReadyFor(2), isFalse);
    expect(TopicDecksBrowserCache.privateReadyFor(null), isFalse);
  });

  test('clear drops private decks so the next user cannot see them', () {
    TopicDecksBrowserCache.privateOwnerUserId = 1;
    TopicDecksBrowserCache.privateDecks = [_topic(10)];
    TopicDecksBrowserCache.privateTotal = 1;
    TopicDecksBrowserCache.privateOffset = 1;
    TopicDecksBrowserCache.hasMorePrivate = false;

    TopicDecksBrowserCache.clear();

    expect(TopicDecksBrowserCache.privateReadyFor(1), isFalse);
    expect(TopicDecksBrowserCache.privateDecks, isNull);
  });
}
