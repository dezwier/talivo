import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:flutter/foundation.dart';

/// Fired when the user's cards changed (made, edited, deleted, moved, a topic share accepted:
/// [request]) or fell due ([requestDue]). [LearnScreen] listens: in view it loads its counts
/// again, and the New and Practice packs, or the Review pack, are replaced.
class UserCardsDataRefreshNotifier extends ChangeNotifier {
  int _generation = 0;
  int get generation => _generation;

  /// While the listeners are told: the cards fell due, nothing else about them changed.
  bool get isDueOnly => _isDueOnly;
  bool _isDueOnly = false;

  void request({int? userId}) {
    FilterSheetTopicCountsRefresh.request(userId: userId);
    _generation++;
    notifyListeners();
  }

  /// A "cards due" notification was tapped.
  void requestDue() {
    _generation++;
    _isDueOnly = true;
    notifyListeners();
    _isDueOnly = false;
  }
}
