import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/topics/presentation/coordinators/default_filter_sheet_topic_actions_delegate.dart';

void main() {
  test('a deck followed in the add-deck drawer is ticked in the open filter',
      () {
    // A1.1 (64) and a private deck (9) listed, only A1.1 ticked; A1.2 (65)
    // followed in the drawer.
    final next =
        DefaultFilterSheetTopicActionsDelegate.nextSelectionAfterRefresh(
      selectedTopicIds: {64},
      refreshedIds: {64, 65, 9},
      hadAllSelected: false,
      previousTopicIds: {64, 9},
    );
    expect(next, {64, 65});
  });

  test('a deck unfollowed in the drawer leaves the filter', () {
    final next =
        DefaultFilterSheetTopicActionsDelegate.nextSelectionAfterRefresh(
      selectedTopicIds: {64, 65},
      refreshedIds: {64},
      hadAllSelected: false,
      previousTopicIds: {64, 65},
    );
    expect(next, {64});
  });
}
