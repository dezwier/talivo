import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Learn hub widgets the first-run app tour points at (app_home_tour_coordinator.dart).
/// The Learn hubs of Words and of Phrases can be mounted together, so a global key for each kind.
class LearnHubTourKeys {
  const LearnHubTourKeys._();

  /// The Learn card with its Start learning button; also the hub's own tips' Learn step.
  static GlobalKey startLearning(CardKind kind) => _startLearning[kind]!;

  static final Map<CardKind, GlobalKey> _startLearning = {
    for (final kind in CardKind.values) kind: GlobalKey(debugLabel: 'learn-hub-start-learning-${kind.name}'),
  };
}
