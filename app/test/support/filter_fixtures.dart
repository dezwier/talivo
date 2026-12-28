import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';

/// Filter state with topic 1 and every status selected; word types default to all.
class StubFilterState implements FilterState {
  StubFilterState({
    Set<String>? wordTypes,
  }) : selectedWordTypes = wordTypes ?? Set<String>.from(kAllConceptWordTypes);

  @override
  Set<int> get selectedTopicIds => {1};

  @override
  bool get showLemmasWithoutTopic => true;


  @override
  final Set<String> selectedWordTypes;
}
