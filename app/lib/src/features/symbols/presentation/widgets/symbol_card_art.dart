import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/common_widgets/card_photo_glow.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';

/// The picture at the top of a symbol's card, as a rule's card has one ([TheoryCardArt]): abstract
/// shapes drawn in code, only to decorate. Its colours are its deck's (Hiragana one palette,
/// Katakana another), its motif its row's (the ka-row, the sa-row), so the symbols taught together
/// look alike; from one round of motifs to the next the two shape colours swap.
class SymbolCardArt extends StatelessWidget {
  const SymbolCardArt({super.key, required this.deckIndex, required this.groupIndex, this.fade = 0});

  /// Where the symbol's deck is among the language's decks, and its row within that deck.
  final int deckIndex;
  final int groupIndex;

  /// The share of the height, at the foot, that fades out into the card; 0: none.
  final double fade;

  static const artKey = 'symbol-card-art';

  /// The decks' palettes in turn ([kAvatarStylePalettes]): navy, terracotta, forest, plum, ...
  static const deckPalettes = [4, 1, 7, 5, 0, 3, 2, 6];

  /// The art of [card] on [board]; null for a symbol the board does not have.
  static SymbolCardArt? of(SymbolBoard board, SymbolCard card, {Key? key, double fade = 0}) {
    final deckIndex = board.decks.indexWhere((deck) => deck.key == card.deckKey);
    if (deckIndex < 0) return null;
    final groupIndex = board.decks[deckIndex].groups.indexWhere((group) => group.key == card.groupKey);
    return SymbolCardArt(key: key, deckIndex: deckIndex, groupIndex: groupIndex < 0 ? 0 : groupIndex, fade: fade);
  }

  AvatarStylePalette get palette {
    final p = kAvatarStylePalettes[deckPalettes[deckIndex % deckPalettes.length]];
    return (groupIndex ~/ AvatarStyleArt.motifs).isOdd ? AvatarStylePalette(p.background, p.secondary, p.primary) : p;
  }

  int get motif => groupIndex % AvatarStyleArt.motifs;

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      painter: TheoryCardArtPainter(motif: motif, palette: palette),
      child: const SizedBox.expand(),
    );
    return ExcludeSemantics(
      child: fade <= 0
          ? art
          : ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => CardPhotoGlow.photoFade(bounds, portion: fade),
              child: art,
            ),
    );
  }
}
