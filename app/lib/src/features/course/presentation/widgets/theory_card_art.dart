import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/common_widgets/card_photo_glow.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';

/// The picture at the top of a theory card (cards have no image): abstract shapes drawn in code,
/// like the profile avatars (`LfdAvatar` in lfd_account; motifs made for a wide band). The colours
/// are the card's topic's ([TheoryCardTopic.palette]), so a stop's cards go together; the card's id
/// picks the motif, always the same for a card, and neighbours differ. Its foot fades out onto the
/// card's surface ([fade]), as a vocab card's photo does.
class TheoryCardArt extends StatelessWidget {
  const TheoryCardArt({super.key, required this.seed, required this.topic, this.fade = 0});

  /// The card's id.
  final int seed;
  final TheoryCardTopic topic;

  /// The share of the height, at the foot, that fades out ([CardPhotoGlow.photoFade]); 0: none.
  final double fade;

  static const motifs = AvatarStyleArt.motifs;

  /// (motif, swapped) for [seed]: the motif steps by one from one id to the next; each round of
  /// motifs swaps the palette's two shape colours, so 16 ids in a row of a topic each look different.
  static (int, bool) choice(int seed) {
    final id = seed.abs();
    return (id % motifs, (id ~/ motifs).isOdd);
  }

  /// [topic]'s palette as [seed] draws it.
  static AvatarStylePalette paletteOf(int seed, TheoryCardTopic topic) {
    final p = topic.palette;
    return choice(seed).$2 ? AvatarStylePalette(p.background, p.secondary, p.primary) : p;
  }

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      painter: TheoryCardArtPainter(motif: choice(seed).$1, palette: paletteOf(seed, topic)),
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

/// Draws motif [motif] in [palette] across any box ([AvatarStyleArt.paintBand]).
class TheoryCardArtPainter extends CustomPainter {
  const TheoryCardArtPainter({required this.motif, required this.palette});

  final int motif;
  final AvatarStylePalette palette;

  @override
  void paint(Canvas canvas, Size size) => AvatarStyleArt.paintBand(canvas, size, motif: motif, palette: palette);

  @override
  bool shouldRepaint(TheoryCardArtPainter oldDelegate) =>
      oldDelegate.motif != motif ||
      oldDelegate.palette.background != palette.background ||
      oldDelegate.palette.primary != palette.primary ||
      oldDelegate.palette.secondary != palette.secondary;
}
