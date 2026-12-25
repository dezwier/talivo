import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/cards_view_store.dart';

/// What the Cards tab's cards show on their front, in Words and Rules (Symbols: [SymbolsView]): the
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

/// What a symbol of the Cards tab shows.
enum SymbolsViewMode {
  /// The symbol with its sound: the explanation.
  both,

  /// The symbol alone.
  symbol,

  /// The sound alone, in the learner's letters: the symbol is to be recalled.
  sound,
}

/// The Symbols Cards tab's view: its view button goes round [SymbolsViewMode], for the grid's
/// tiles and for the full cards opened from one. Kept on the device ([CardsViewStore]).
class SymbolsView extends ValueNotifier<SymbolsViewMode> {
  SymbolsView._() : super(SymbolsViewMode.both) {
    unawaited(_load());
  }

  static final SymbolsView instance = SymbolsView._();
  static const _store = CardsViewStore();

  Future<void> _load() async {
    final saved = await _store.loadSymbols();
    for (final mode in SymbolsViewMode.values) {
      if (mode.name == saved) value = mode;
    }
  }

  /// On to the next view.
  Future<void> next() {
    value = SymbolsViewMode.values[(value.index + 1) % SymbolsViewMode.values.length];
    return _store.saveSymbols(value.name);
  }
}
