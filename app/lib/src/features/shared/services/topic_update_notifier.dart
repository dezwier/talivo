import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Simple notifier for topic update events.
/// Used to notify other tabs when a topic is updated (e.g., followed/unfollowed)
/// without triggering a full reload.
class TopicUpdateNotifier extends ChangeNotifier {
  static final TopicUpdateNotifier _instance = TopicUpdateNotifier._internal();
  factory TopicUpdateNotifier() => _instance;
  TopicUpdateNotifier._internal();

  Topic? _updatedTopic;

  Topic? get updatedTopic => _updatedTopic;

  /// Notify listeners that a topic has been updated.
  /// This should be called after a topic is updated (e.g., followed/unfollowed).
  void notifyTopicUpdated(Topic topic) {
    _updatedTopic = topic;
    notifyListeners();
    // Clear after notifying to avoid stale updates
    _updatedTopic = null;
  }
}

