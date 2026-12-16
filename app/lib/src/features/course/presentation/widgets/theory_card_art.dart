import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';

/// The picture of a theory card without an image (or whose image does not load): abstract shapes in
/// muted colours, drawn in code, like the profile avatars (`LfdAvatar` in lfd_account: the same
/// palettes, motifs made for a wide band). The card's id picks one, always the same for a card;
/// cards next to each other get a different motif and palette.
class TheoryCardArt extends StatelessWidget {
  const TheoryCardArt({super.key, required this.seed});

  /// The card's id.
  final int seed;

  static const motifs = AvatarStyleArt.motifs;
  static const palettes = 8;

  /// (motif, palette) for [seed]: the motif steps by one and the palette by three from one id to
  /// the next, so 64 ids in a row each look different.
  static (int, int) choice(int seed) => AvatarStyleArt.choice(seed);

  @override
  Widget build(BuildContext context) {
    final (motif, palette) = choice(seed);
    return ExcludeSemantics(
      child: CustomPaint(painter: TheoryCardArtPainter(motif: motif, palette: palette), child: const SizedBox.expand()),
    );
  }
}

/// Draws motif [motif] in palette [palette] across any box ([AvatarStyleArt.paintBand]).
class TheoryCardArtPainter extends CustomPainter {
  const TheoryCardArtPainter({required this.motif, required this.palette});

  final int motif;
  final int palette;

  @override
  void paint(Canvas canvas, Size size) => AvatarStyleArt.paintBand(
        canvas,
        size,
        motif: motif,
        palette: kAvatarStylePalettes[palette % kAvatarStylePalettes.length],
      );

  @override
  bool shouldRepaint(TheoryCardArtPainter oldDelegate) =>
      oldDelegate.motif != motif || oldDelegate.palette != palette;
}
