import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FilterSheetTopicCountsRefreshNotifier', () {
    test('appliesTo matches last requested user', () {
      final notifier = FilterSheetTopicCountsRefreshNotifier();
      notifier.request(userId: 5);
      expect(notifier.appliesTo(5), isTrue);
      expect(notifier.appliesTo(6), isFalse);
    });

    test('request notifies listeners', () {
      final notifier = FilterSheetTopicCountsRefreshNotifier();
      var calls = 0;
      notifier.addListener(() => calls++);
      notifier.request(userId: 1);
      expect(calls, 1);
    });
  });
}
