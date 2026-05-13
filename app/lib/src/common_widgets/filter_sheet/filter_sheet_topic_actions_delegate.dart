import 'package:flutter/widgets.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

class FilterSheetTopicActionUpdate {
  final List<Topic>? topics;
  final Set<int>? selectedTopicIds;
  final bool? showLemmasWithoutTopic;
  final bool schedulePreview;

  const FilterSheetTopicActionUpdate({
    this.topics,
    this.selectedTopicIds,
    this.showLemmasWithoutTopic,
    this.schedulePreview = true,
  });
}

typedef ApplyFilterSheetTopicActionUpdate = void Function(
  FilterSheetTopicActionUpdate update,
);

abstract class FilterSheetTopicActionsDelegate {
  const FilterSheetTopicActionsDelegate();

  bool canHandleTopicAction({
    required Topic topic,
    required User? currentUser,
  });

  Future<void> onTopicAction({
    required BuildContext context,
    required Topic topic,
    required User? currentUser,
    required List<Topic> topics,
    required Set<int> selectedTopicIds,
    required ApplyFilterSheetTopicActionUpdate applyUpdate,
  });

  Future<void> onCreateTopic({
    required BuildContext context,
    required User? currentUser,
    required List<Topic> topics,
    required Set<int> selectedTopicIds,
    required ApplyFilterSheetTopicActionUpdate applyUpdate,
  });
}
