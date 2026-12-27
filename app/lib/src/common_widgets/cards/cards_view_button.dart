import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;

import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Words and Rules Cards tabs' view button, floating over the grid and over the full cards
/// opened from it: switches every card between immersion and test ([CardsView]). It shows the view it is in (a
/// book: immersion; a graduation cap: test).
class CardsViewButton extends StatelessWidget {
  const CardsViewButton({super.key});

  static const buttonKey = 'cards-view-button';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<bool>(
      valueListenable: CardsView.instance,
      builder: (context, test, _) => FloatingRoundButton(
        key: const ValueKey<String>(buttonKey),
        symbol: test ? 'graduationcap' : 'book',
        icon: test ? Icons.school : Icons.menu_book,
        tooltip: test ? l10n.dictionaryCardsFabLearningMode : l10n.dictionaryCardsFabTestingMode,
        onPressed: () => unawaited(CardsView.instance.toggle()),
      ),
    );
  }
}

/// The Symbols Cards tab's view button: goes round the symbol with its sound (an eye), the symbol
/// alone (a book) and the sound alone (a graduation cap) ([SymbolsView]).
class SymbolsViewButton extends StatelessWidget {
  const SymbolsViewButton({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<SymbolsViewMode>(
      valueListenable: SymbolsView.instance,
      builder: (context, mode, _) => FloatingRoundButton(
        key: const ValueKey<String>(CardsViewButton.buttonKey),
        symbol: switch (mode) {
          SymbolsViewMode.both => 'eye',
          SymbolsViewMode.symbol => 'book',
          SymbolsViewMode.sound => 'graduationcap',
        },
        icon: switch (mode) {
          SymbolsViewMode.both => Icons.visibility,
          SymbolsViewMode.symbol => Icons.menu_book,
          SymbolsViewMode.sound => Icons.school,
        },
        // What a tap goes to.
        tooltip: switch (mode) {
          SymbolsViewMode.both => l10n.dictionaryCardsFabLearningMode,
          SymbolsViewMode.symbol => l10n.dictionaryCardsFabTestingMode,
          SymbolsViewMode.sound => l10n.symbolsViewBoth,
        },
        onPressed: () => unawaited(SymbolsView.instance.next()),
      ),
    );
  }
}

/// Round buttons floating at the bottom right of a Cards screen (a child of its Stack), in line
/// with the edge of Apple's floating bar and in front of a turning card.
///
/// [covered] while the full cards lie over the screen: its buttons are hidden, so a full card
/// that turns does not bring them in front of the full cards' own buttons.
class CardsFloatingButtons extends StatelessWidget {
  const CardsFloatingButtons({super.key, required this.children, this.covered = false, this.opacity});

  final List<Widget> children;
  final bool covered;

  /// The buttons come and go with it (the full cards opening and closing); null: there.
  final Animation<double>? opacity;

  @override
  Widget build(BuildContext context) {
    final buttons = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: 10),
          child,
        ],
      ],
    );
    return Positioned(
      right: 20,
      bottom: MediaQuery.paddingOf(context).bottom + 12,
      // The buttons keep their state (and their keys) while hidden.
      child: Visibility(
        visible: !covered,
        maintainState: true,
        child: AboveTurningCards(child: opacity == null ? buttons : FadeTransition(opacity: opacity!, child: buttons)),
      ),
    );
  }
}
