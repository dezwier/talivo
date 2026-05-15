import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FilterSheetResourceCache.invalidateTopicCountsForUser', () {
    final cache = FilterSheetResourceCache.instance;
    final topics = <Topic>[
      Topic(id: 1, name: 'A', createdByUserId: 10),
      Topic(id: 2, name: 'B', createdByUserId: 10),
    ];
    const langs = ['en', 'fr'];

    test('clears memory counts for the given user only', () {
      cache.putTopicCounts(1, langs, topics, {1: 5, 2: 3});
      cache.putTopicCounts(2, langs, topics, {1: 9, 2: 1});

      expect(cache.peekTopicCounts(1, langs, topics), isNotNull);
      expect(cache.peekTopicCounts(2, langs, topics), isNotNull);

      cache.invalidateTopicCountsForUser(1);

      expect(cache.peekTopicCounts(1, langs, topics), isNull);
      expect(cache.peekTopicCounts(2, langs, topics), isNotNull);
    });
  });
}
