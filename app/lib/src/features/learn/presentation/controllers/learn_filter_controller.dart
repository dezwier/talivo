import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/concept_filter_controller.dart';

/// Controller for managing learn filter state and logic.
class LearnFilterController extends ConceptFilterController {
  LearnFilterController(super.authProvider, {required CardKind kind}) : super(fixedCardKind: kind);

  /// Tracks the last user id so we can reset topic selection when user switches.
  int? _previousUserId;

  @override
  Set<int> get defaultTopicIds => {};

  @override
  void updateUserDependentState() {
    // On login, logout, or user switch: reset topic selection so the learn screen
    // will set "all topics" for the new user when topics load (all cards + all topic
    // buttons enabled in filter sheet).
    final userId = authProvider.currentUser?.id;
    if (userId != _previousUserId) {
      _previousUserId = userId;
      applyFilterValues(topicIds: {});
    }
    super.updateUserDependentState();
  }
}
