import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:flutter/foundation.dart';

/// Fired when the user's card set changes outside normal navigation (e.g. accepted a topic share).
/// [LearnScreen] and [DictionaryScreen] listen and reload their stacks.
class UserCardsDataRefreshNotifier extends ChangeNotifier {
  int _generation = 0;
  int get generation => _generation;

  void request({int? userId}) {
    FilterSheetTopicCountsRefresh.request(userId: userId);
    _generation++;
    notifyListeners();
  }
}
