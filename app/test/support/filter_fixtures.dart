import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';

/// Filter state with topic 1 and every status selected; card kinds and word
/// types default to all.
class StubFilterState implements FilterState {
  StubFilterState({
    Set<String>? cardKinds,
    Set<String>? wordTypes,
  })  : selectedCardKinds = cardKinds ?? Set<String>.from(kAllCardKinds),
        selectedWordTypes = wordTypes ?? Set<String>.from(kAllConceptWordTypes);

  @override
  Set<int> get selectedTopicIds => {1};

  @override
  bool get showLemmasWithoutTopic => true;

  @override
  Set<String> get selectedLearningStatus =>
      Set<String>.from(kAllLearningStatuses);

  @override
  final Set<String> selectedCardKinds;

  @override
  final Set<String> selectedWordTypes;
}
