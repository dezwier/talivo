import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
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

  PrivateDecksPage page(int id) => (decks: [_topic(id)], total: 1, offset: 1, hasMore: false);

  test('private cache is not ready for a different user', () {
    TopicDecksBrowserCache.writePrivate(1, CardKind.words, page(10));

    expect(TopicDecksBrowserCache.privateFor(1, CardKind.words)?.decks.single.id, 10);
    expect(TopicDecksBrowserCache.privateFor(2, CardKind.words), isNull);
    expect(TopicDecksBrowserCache.privateFor(null, CardKind.words), isNull);
  });

  test('clear drops private decks so the next user cannot see them', () {
    TopicDecksBrowserCache.writePrivate(1, CardKind.words, page(10));

    TopicDecksBrowserCache.clear();

    expect(TopicDecksBrowserCache.privateFor(1, CardKind.words), isNull);
  });

  test('each kind has its own private and community decks', () {
    TopicDecksBrowserCache.writePrivate(1, CardKind.words, page(10));
    TopicDecksBrowserCache.writeCommunity(1, CardKind.words, (decks: [_topic(20)], total: 1));

    expect(TopicDecksBrowserCache.privateFor(1, CardKind.sentences), isNull);
    expect(TopicDecksBrowserCache.communityFor(1, CardKind.sentences), isNull);

    TopicDecksBrowserCache.writePrivate(1, CardKind.sentences, page(11));
    TopicDecksBrowserCache.writeCommunity(1, CardKind.sentences, (decks: [_topic(21)], total: 1));

    expect(TopicDecksBrowserCache.privateFor(1, CardKind.words)?.decks.single.id, 10);
    expect(TopicDecksBrowserCache.privateFor(1, CardKind.sentences)?.decks.single.id, 11);
    expect(TopicDecksBrowserCache.communityFor(1, CardKind.words)?.decks.single.id, 20);
    expect(TopicDecksBrowserCache.communityFor(1, CardKind.sentences)?.decks.single.id, 21);
  });

  test("another user's write drops every kind of the previous one", () {
    TopicDecksBrowserCache.writePrivate(1, CardKind.words, page(10));
    TopicDecksBrowserCache.writeCommunity(1, CardKind.words, (decks: [_topic(20)], total: 1));

    TopicDecksBrowserCache.writePrivate(2, CardKind.sentences, page(11));
    TopicDecksBrowserCache.writeCommunity(2, CardKind.sentences, (decks: [_topic(21)], total: 1));

    expect(TopicDecksBrowserCache.privateFor(2, CardKind.words), isNull);
    expect(TopicDecksBrowserCache.communityFor(2, CardKind.words), isNull);
  });
}
