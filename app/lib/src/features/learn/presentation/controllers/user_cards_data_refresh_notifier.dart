import 'package:flutter/foundation.dart';

/// Fired when the user's card set changes outside normal navigation (e.g. accepted a topic share).
/// [LearnScreen] and [DictionaryScreen] listen and reload their stacks.
class UserCardsDataRefreshNotifier extends ChangeNotifier {
  static final UserCardsDataRefreshNotifier _instance =
      UserCardsDataRefreshNotifier._internal();
  factory UserCardsDataRefreshNotifier() => _instance;
  UserCardsDataRefreshNotifier._internal();

  int _generation = 0;
  int get generation => _generation;

  void request() {
    _generation++;
    notifyListeners();
  }
}
