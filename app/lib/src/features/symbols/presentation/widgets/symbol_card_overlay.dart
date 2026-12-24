import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/widgets/theory_card_overlay.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_art.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';

/// A symbol's card ([SymbolFlipCard]) open over the screen it was tapped on, as a rule's card
/// opens ([TheoryCardOverlay]: the screen dimmed behind it; a tap beside it, Back, or sliding it
/// away closes it). Sits last in the screen's Stack; without a [card] it shows nothing.
class SymbolCardOverlay extends StatelessWidget {
  const SymbolCardOverlay({super.key, required this.card, required this.board, required this.onClose});

  final SymbolCard? card;
  final SymbolBoard? board;
  final VoidCallback onClose;

  static const cardKey = 'symbol-card-overlay';

  @override
  Widget build(BuildContext context) {
    final card = this.card;
    final board = this.board;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: card == null || board == null
          ? const SizedBox.shrink()
          : TheoryCardOverlay(
              key: const ValueKey<String>(cardKey),
              onClose: onClose,
              child: SymbolFlipCard(
                key: ValueKey<String>(card.key),
                card: card,
                learningLanguage: board.learningLanguage,
                deckName: board.deck(card.deckKey)?.name,
                art: SymbolCardArt.of(board, card) == null
                    ? null
                    : (fade) => SymbolCardArt.of(
                          board,
                          card,
                          key: const ValueKey<String>(SymbolCardArt.artKey),
                          fade: fade,
                        )!,
              ),
            ),
    );
  }
}
