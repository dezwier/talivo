import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;

import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Cards tab's view button, floating over the grid and over the full cards opened from it:
/// switches every card between immersion and test ([CardsView]). It shows the view it is in (a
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

/// Round buttons floating at the bottom right of a Cards screen (a child of its Stack), in line
/// with the edge of Apple's floating bar and in front of a turning card.
class CardsFloatingButtons extends StatelessWidget {
  const CardsFloatingButtons({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: 20,
      bottom: MediaQuery.paddingOf(context).bottom + 12,
      child: AboveTurningCards(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0) const SizedBox(height: 10),
              child,
            ],
          ],
        ),
      ),
    );
  }
}
