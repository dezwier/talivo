import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

Topic _topic({
  required int id,
  required String name,
  int createdByUserId = 1,
  String visibility = 'private',
  String wordType = 'sentences',
  int sharedWithUsersCount = 0,
  bool? userTopicOwner,
  bool? userShared,
  bool? userSubscribed,
}) {
  return Topic(
    id: id,
    name: name,
    createdByUserId: createdByUserId,
    visibility: visibility,
    wordType: wordType,
    sharedWithUsersCount: sharedWithUsersCount,
    userTopicOwner: userTopicOwner,
    userShared: userShared,
    userSubscribed: userSubscribed,
  );
}

void main() {
  group('FilterSheetTopicOrder', () {
    test('orders own private, borrowed private, then public', () {
      const userId = 1;
      final publicWords = _topic(
        id: 1,
        name: 'Zebra public',
        visibility: 'public',
        wordType: 'words',
        userTopicOwner: true,
      );
      final ownPrivate = _topic(
        id: 2,
        name: 'Beta own',
        userTopicOwner: true,
      );
      final ownShared = _topic(
        id: 3,
        name: 'Alpha shared',
        userTopicOwner: true,
        sharedWithUsersCount: 2,
      );
      final borrowed = _topic(
        id: 4,
        name: 'Borrowed',
        createdByUserId: 99,
        userShared: true,
      );
      final publicSentences = _topic(
        id: 5,
        name: 'Apple public',
        visibility: 'public',
        wordType: 'sentences',
        userSubscribed: true,
        createdByUserId: 99,
      );

      final ids = FilterSheetTopicOrder.flattened(
        [publicWords, ownPrivate, ownShared, borrowed, publicSentences],
        userId: userId,
      ).map((t) => t.id).toList();

      expect(ids, [3, 2, 4, 5, 1]);
    });
  });
}
