import 'package:flutter/material.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_drawer.dart';

/// Opens the create-topic drawer (bottom sheet). Use [onTopicCreated] to run
/// logic after a topic is created (e.g. refresh local state).
/// [isSubscriber] and [onOpenMembershipDrawer] control free-user limit message and membership CTA.
void showCreateTopicDialog(
  BuildContext context, {
  VoidCallback? onTopicCreated,
  bool isSubscriber = true,
  VoidCallback? onOpenMembershipDrawer,
}) {
  showCreateTopicDrawer(
    context,
    onTopicCreated: onTopicCreated,
    isSubscriber: isSubscriber,
    onOpenMembershipDrawer: onOpenMembershipDrawer,
  );
}
