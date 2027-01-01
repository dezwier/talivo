import 'dart:async';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:flutter/foundation.dart';

/// Fired when the user's cards changed (made, edited, deleted, moved, a topic share accepted:
/// [request]). [LearnScreen] listens: in view it loads its counts again, and the next top-up
/// replaces its packs. The Cards lists kept on the device are due from then on.
class UserCardsDataRefreshNotifier extends ChangeNotifier {
  UserCardsDataRefreshNotifier({int? Function()? signedInUserId}) : _signedInUserId = signedInUserId;

  /// Whose lists are kept here: the `userId` of a [request] can be the owner of a shared card.
  final int? Function()? _signedInUserId;

  int _generation = 0;
  int get generation => _generation;

  void request({int? userId}) {
    final signedIn = _signedInUserId;
    final keeper = signedIn == null ? userId : signedIn();
    if (keeper != null) unawaited(CardsListStore.markDue(keeper));
    FilterSheetTopicCountsRefresh.request(userId: userId);
    _generation++;
    notifyListeners();
  }
}
