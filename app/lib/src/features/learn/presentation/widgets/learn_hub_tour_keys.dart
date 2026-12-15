import 'package:flutter/widgets.dart';

/// Learn hub widgets the first-run app tour points at (app_home_tour_coordinator.dart).
/// One Learn hub is mounted at a time, so a global key each.
class LearnHubTourKeys {
  const LearnHubTourKeys._();

  /// The Learn card with its Start learning button; also the hub's own tips' Learn step.
  static final GlobalKey startLearning =
      GlobalKey(debugLabel: 'learn-hub-start-learning');
}
