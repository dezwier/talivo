import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Whether the Cards list shows card-shaped placeholders instead of cards or
/// "No cards yet". A new learner's Cards screen loads empty under the language
/// picker; while it then switches to the chosen language, placeholders show
/// rather than that empty list.
bool showCardsLoadingPlaceholders({
  required bool isLoggedIn,
  required bool deferLoad,
  required bool loadStarted,
  required bool loadCompleted,
  required bool isLoading,
  required bool languageSwitching,
  required bool hasItems,
}) {
  if (!isLoggedIn) return false;
  if (deferLoad && loadStarted && !loadCompleted) return true;
  return !hasItems && (!loadCompleted || isLoading || languageSwitching);
}

/// Whether the Cards list has finished loading for the current language.
bool cardsListSettledFor({
  required bool isLoggedIn,
  required bool loadCompleted,
  required bool isLoading,
  required bool languageSwitching,
}) =>
    !isLoggedIn || (loadCompleted && !isLoading && !languageSwitching);

/// The latest [cardsListSettledFor] of the Words and of the Phrases list, reported on each
/// build of its body. The first-run app tour waits for the Words list, so the tour opens on
/// the cards instead of over them arriving.
class CardsListSettled {
  const CardsListSettled._();

  static final Set<CardKind> _unsettled = {};

  static void report(CardKind kind, {required bool settled}) =>
      settled ? _unsettled.remove(kind) : _unsettled.add(kind);

  @visibleForTesting
  static void debugReset() => _unsettled.clear();

  /// Returns once the list of [kind] has stayed settled for [settleFor] (a language
  /// switch may only begin a moment after the picker closes), or after
  /// [timeout] whatever its state.
  static Future<void> waitUntilSettled(
    CardKind kind, {
    Duration poll = const Duration(milliseconds: 100),
    Duration settleFor = const Duration(milliseconds: 600),
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final clock = Stopwatch()..start();
    var settledSince = !_unsettled.contains(kind) ? Duration.zero : null;
    while (clock.elapsed < timeout) {
      if (_unsettled.contains(kind)) {
        settledSince = null;
      } else {
        settledSince ??= clock.elapsed;
        if (clock.elapsed - settledSince >= settleFor) return;
      }
      await Future<void>.delayed(poll);
    }
  }
}
