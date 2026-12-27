import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_art.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';

/// A symbol of a [board] as a cell of a grid (the Cards tab's, a bin's, a lesson report's): its
/// [SymbolTile] in its card's colour, as strong as it is learned ([tintStrength]), faint when not
/// learned yet, with a dot when it is due and a check when mastered. It shows what the view
/// picks ([SymbolsView]): the symbol with its sound, the symbol alone, the sound alone. Without
/// a [board] (none in hand) it is dressed as the first deck's first row.
class SymbolBoardTile extends StatelessWidget {
  const SymbolBoardTile({
    super.key,
    required this.board,
    required this.card,
    required this.height,
    required this.onTap,
    this.dimmed,
  });

  final SymbolBoard? board;
  final SymbolCard card;
  final double height;
  final VoidCallback? onTap;

  /// Faint; null: when the symbol is not learned yet.
  final bool? dimmed;

  /// Between the cells of a symbols grid, and between its rows.
  static const gap = 8.0;

  /// How many symbols stand across, the same for every deck so every box is as wide: as many as
  /// the first row taught (a, i, u, e, o: five; an Amharic letter's vowel orders: seven). A row
  /// with fewer ends before the right edge.
  static int columnsFor(SymbolBoard? board) {
    final first = board == null || board.decks.isEmpty || board.decks.first.groups.isEmpty ? 5 : board.decks.first.groups.first.symbols.length;
    return first > 7 ? 5 : first.clamp(3, 7);
  }

  /// A cell's height, from its width: square, within what a symbol and its sound need.
  static double cellHeight(double cellWidth) => cellWidth.clamp(56.0, 76.0);

  /// A cell's height in a grid [width] wide with [columns] across.
  static double heightFor(double width, int columns) =>
      cellHeight(CardTileRow.cellWidth(width, columns, spacing: gap));

  /// How strongly a learned symbol's box takes its card's colour: faint in the first bin, more
  /// with every bin, the full colour once mastered.
  static double tintStrength(SymbolCard card, int graduationBin) {
    if (!card.inDeck) return 0;
    if (card.graduated) return 1;
    final steps = (graduationBin - 1).clamp(1, 99);
    return 0.10 + 0.45 * ((card.leitnerBin - 1).clamp(0, steps) / steps);
  }

  @override
  Widget build(BuildContext context) {
    final board = this.board;
    final strength = tintStrength(card, board?.leitner.graduationBin ?? LeitnerSettings.defaultGraduationBin);
    final look = (board == null ? null : SymbolCardLook.of(board, card)) ?? const SymbolCardLook();
    final colour = SymbolCardArt(deckIndex: look.deckIndex, groupIndex: look.groupIndex).palette.background;
    return ValueListenableBuilder<SymbolsViewMode>(
      valueListenable: SymbolsView.instance,
      builder: (context, view, _) => SymbolTile(
        card: card,
        size: height,
        expand: true,
        dimmed: dimmed ?? !card.inDeck,
        showSymbol: view != SymbolsViewMode.sound,
        showSound: view != SymbolsViewMode.symbol,
        tint: strength > 0 ? colour.withValues(alpha: strength) : null,
        badge: _badge(context),
        onTap: onTap,
      ),
    );
  }

  Widget? _badge(BuildContext context) {
    // On its full colour the check is drawn in the box's own ink ([SymbolTile]).
    if (card.graduated) return const Icon(Icons.check_circle_rounded, size: 13);
    if (card.inDeck && card.due) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.tertiary, shape: BoxShape.circle),
      );
    }
    return null;
  }
}
