import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_drawer.dart';

/// Opens the create-topic drawer (bottom sheet). Use [onTopicCreated] to run
/// logic after a topic is created (e.g. refresh local state).
/// [isSubscriber] and [onOpenPremiumDrawer] control free-user limit message and premium CTA.
void showCreateTopicDialog(
  BuildContext context, {
  required CardKind kind,
  VoidCallback? onTopicCreated,
  VoidCallback? onTopicsChanged,
  bool isSubscriber = true,
  VoidCallback? onOpenPremiumDrawer,
  String? titleOverride,
  bool showCommunityDecksSection = false,
}) {
  showCreateTopicDrawer(
    context,
    kind: kind,
    onTopicCreated: onTopicCreated,
    onTopicsChanged: onTopicsChanged,
    isSubscriber: isSubscriber,
    onOpenPremiumDrawer: onOpenPremiumDrawer,
    titleOverride: titleOverride,
    showCommunityDecksSection: showCommunityDecksSection,
  );
}
