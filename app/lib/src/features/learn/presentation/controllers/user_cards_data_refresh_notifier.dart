import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:flutter/foundation.dart';

/// Fired when the user's cards changed (made, edited, deleted, moved, a topic share accepted:
/// [request]). [LearnScreen] listens: in view it loads its counts again, and the next top-up
/// replaces its packs.
class UserCardsDataRefreshNotifier extends ChangeNotifier {
  int _generation = 0;
  int get generation => _generation;

  void request({int? userId}) {
    FilterSheetTopicCountsRefresh.request(userId: userId);
    _generation++;
    notifyListeners();
  }
}
