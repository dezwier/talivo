import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/cards_view_store.dart';

/// What the Cards tab's cards show on their front, in every mode (Symbols, Words, Rules): the
/// learning language itself (immersion, `false`) or what to recall it from (test, `true`). Their
/// back explains, either way. Picked with the view button (CardsViewButton), the same for the
/// small cards of a grid and the full cards opened from it, and kept on the device
/// ([CardsViewStore]).
class CardsView extends ValueNotifier<bool> {
  CardsView._() : super(false) {
    unawaited(_load());
  }

  static final CardsView instance = CardsView._();
  static const _store = CardsViewStore();

  bool get test => value;

  Future<void> _load() async {
    final saved = await _store.loadTest();
    if (saved) value = true;
  }

  Future<void> toggle() {
    value = !value;
    return _store.saveTest(value);
  }
}
