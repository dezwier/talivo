import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';

class DefaultFilterSheetTopicActionsDelegate
    extends FilterSheetTopicActionsDelegate {
  const DefaultFilterSheetTopicActionsDelegate({required this.kind});

  /// The decks the sheet lists.
  final CardKind kind;

  @override
  bool canHandleTopicAction({
    required Topic topic,
    required User? currentUser,
  }) {
    if (currentUser == null) return false;
    final canEditTopic =
        topic.userTopicOwner == true || topic.createdByUserId == currentUser.id;
    final canShareTopic = topic.visibility == 'private' &&
        currentUser.isAdmin &&
        topic.createdByUserId == currentUser.id;
    final isBorrowedTopic = topic.createdByUserId != currentUser.id &&
        (topic.userSubscribed == true || topic.userShared == true);
    final canViewBorrowed = isBorrowedTopic &&
        (topic.visibility == 'public' || topic.userShared == true);
    return canEditTopic || canShareTopic || canViewBorrowed;
  }

  @override
  Future<void> onTopicAction({
    required BuildContext context,
    required Topic topic,
    required User? currentUser,
    required List<Topic> topics,
    required Set<int> selectedTopicIds,
    required ApplyFilterSheetTopicActionUpdate applyUpdate,
  }) async {
    if (currentUser == null) return;
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: (updatedTopic) {
        final optimistic = List<Topic>.from(topics);
        final idx = optimistic.indexWhere((t) => t.id == updatedTopic.id);
        if (idx != -1) {
          optimistic[idx] = updatedTopic;
          applyUpdate(FilterSheetTopicActionUpdate(topics: optimistic));
        }
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!context.mounted) return;
          final refreshedTopics = await _refreshTopics(context);
          if (!context.mounted || refreshedTopics == null) return;
          applyUpdate(FilterSheetTopicActionUpdate(topics: refreshedTopics));
        });
      },
    );
  }

  @override
  Future<void> onCreateTopic({
    required BuildContext context,
    required User? currentUser,
    required List<Topic> topics,
    required Set<int> selectedTopicIds,
    required ApplyFilterSheetTopicActionUpdate applyUpdate,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    // The decks the filter lists (own, followed, shared): every public deck
    // is in [topics], so a deck just followed is new only among these.
    final userId = currentUser?.id;
    final oldTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
      topics,
      userId: userId,
    );
    final hadAllSelected = oldTopicIds.isNotEmpty &&
        oldTopicIds.every((id) => selectedTopicIds.contains(id));

    showCreateTopicDialog(
      context,
      kind: kind,
      isSubscriber: auth.currentUser?.isSubscriber ?? false,
      titleOverride: 'Add Topic Deck',
      showCommunityDecksSection: true,
      onTopicsChanged: () async {
        final refreshedTopics = await _refreshTopics(context);
        if (!context.mounted || refreshedTopics == null) return;
        final nextSelected = nextSelectionAfterRefresh(
          selectedTopicIds: selectedTopicIds,
          refreshedIds: FilterSheetTopicOrder.visibleFilterTopicIds(
            refreshedTopics,
            userId: userId,
          ),
          hadAllSelected: hadAllSelected,
          previousTopicIds: oldTopicIds,
        );
        applyUpdate(
          FilterSheetTopicActionUpdate(
            topics: refreshedTopics,
            selectedTopicIds: nextSelected,
          ),
        );
      },
      onTopicCreated: () async {
        final refreshedTopics = await _refreshTopics(context);
        if (!context.mounted || refreshedTopics == null) return;
        final refreshedIds = FilterSheetTopicOrder.visibleFilterTopicIds(
          refreshedTopics,
          userId: userId,
        );
        final newIds = refreshedIds.difference(oldTopicIds);
        final nextSelected = Set<int>.from(selectedTopicIds)..addAll(newIds);
        applyUpdate(
          FilterSheetTopicActionUpdate(
            topics: refreshedTopics,
            selectedTopicIds: nextSelected,
          ),
        );
      },
      onOpenPremiumDrawer: () {
        Navigator.of(context).pop();
        showPremiumComparisonDrawer(context, source: 'deck_limit');
      },
    );
  }

  /// The filter's decks after the add-deck drawer changed them: decks gone
  /// (unfollowed) leave, decks new among [refreshedIds] (followed, created)
  /// are on.
  @visibleForTesting
  static Set<int> nextSelectionAfterRefresh({
    required Set<int> selectedTopicIds,
    required Set<int> refreshedIds,
    required bool hadAllSelected,
    Set<int> previousTopicIds = const {},
  }) {
    final nextSelected = Set<int>.from(selectedTopicIds)
      ..removeWhere((id) => !refreshedIds.contains(id));
    final newIds = refreshedIds.difference(previousTopicIds);
    nextSelected.addAll(newIds);
    if (hadAllSelected) {
      nextSelected.addAll(refreshedIds);
    }
    return nextSelected;
  }

  Future<List<Topic>?> _refreshTopics(BuildContext context) async {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    await topicsProvider.refresh();
    if (!context.mounted) return null;
    return List<Topic>.from(topicsOfKind(topicsProvider.topics, kind));
  }
}
