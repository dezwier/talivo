import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/topic_deck_hub_selection.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

Topic _topic({
  required int id,
  int createdByUserId = 1,
  String visibility = 'private',
  bool? userTopicOwner,
  bool? userShared,
  bool? userSubscribed,
}) {
  return Topic(
    id: id,
    name: 'T$id',
    createdByUserId: createdByUserId,
    visibility: visibility,
    userTopicOwner: userTopicOwner,
    userShared: userShared,
    userSubscribed: userSubscribed,
  );
}

void main() {
  group('TopicDeckHubSelection', () {
    const hubIds = {1, 2, 3};

    test(
        'All is selected when every hub deck is on, and individual decks are not highlighted',
        () {
      expect(
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: hubIds,
          hubTopicIds: hubIds,
        ),
        isTrue,
      );
      expect(
        TopicDeckHubSelection.highlightedTopicIds(
          selectedTopicIds: hubIds,
          hubTopicIds: hubIds,
        ),
        isEmpty,
      );
    });

    test('All is selected when there are no hub decks', () {
      expect(
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: const {},
          hubTopicIds: const {},
        ),
        isTrue,
      );
    });

    test('a single deck is highlighted and All is not selected', () {
      expect(
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: const {2},
          hubTopicIds: hubIds,
        ),
        isFalse,
      );
      expect(
        TopicDeckHubSelection.highlightedTopicIds(
          selectedTopicIds: const {2},
          hubTopicIds: hubIds,
        ),
        {2},
      );
    });

    test('two or more decks never highlight individually — All is selected', () {
      expect(
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: const {1, 2},
          hubTopicIds: hubIds,
        ),
        isTrue,
      );
      expect(
        TopicDeckHubSelection.highlightedTopicIds(
          selectedTopicIds: const {1, 2},
          hubTopicIds: hubIds,
        ),
        isEmpty,
      );
    });

    test('empty selection is All, not every individual tile', () {
      expect(
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: const {},
          hubTopicIds: hubIds,
        ),
        isTrue,
      );
      expect(
        TopicDeckHubSelection.highlightedTopicIds(
          selectedTopicIds: const {},
          hubTopicIds: hubIds,
        ),
        isEmpty,
      );
    });

    test('constrainedSelection snaps a multi-subset to All hub decks', () {
      final next = TopicDeckHubSelection.constrainedSelection(
        selectedTopicIds: const {1, 2},
        hubTopicIds: hubIds,
      );
      expect(next.isAll, isTrue);
      expect(next.topicIds, hubIds);
      expect(next.showLemmasWithoutTopic, isTrue);
    });

    test('constrainedSelection keeps an exclusive single deck', () {
      final next = TopicDeckHubSelection.constrainedSelection(
        selectedTopicIds: const {2, 99},
        hubTopicIds: hubIds,
      );
      expect(next.isAll, isFalse);
      expect(next.topicIds, {2});
      expect(next.showLemmasWithoutTopic, isFalse);
    });

    test('personal hub topics exclude unfollowed public catalogs', () {
      const userId = 10;
      final owned =
          _topic(id: 1, createdByUserId: userId, userTopicOwner: true);
      final shared = _topic(
        id: 2,
        createdByUserId: 99,
        userShared: true,
      );
      final followed = _topic(
        id: 3,
        createdByUserId: 99,
        visibility: 'public',
        userSubscribed: true,
      );
      final publicCatalog = _topic(
        id: 4,
        createdByUserId: 99,
        visibility: 'public',
      );
      final result = TopicDeckHubSelection.personalHubTopics(
        [owned, shared, followed, publicCatalog],
        userId,
      );
      expect(result.map((t) => t.id).toSet(), {1, 2, 3});
    });
  });
}
