import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One learned theory card in the Cards tab's grid (Theory mode), a small card that turns
/// ([CardTile]). Both sides are its art in its topic's colours, with its topic on a quiet label at
/// the top ("Sounds") and, once graduated, a gold medal in its corner. The front has the title on
/// its foot, the back the card's key there (`č = ch`). The colours are faint in the first bin and
/// grow with every bin, full once graduated ([strength]), as a symbol's tile. A tap opens the
/// card ([onTap]).
class TheoryDeckTile extends StatelessWidget {
  const TheoryDeckTile({
    super.key,
    required this.step,
    required this.card,
    required this.pending,
    required this.onTap,
    this.test = false,
  });

  final CourseStep step;

  /// The step's card (its key, `č = ch`); null when it did not load.
  final TheoryCard? card;

  /// The card is on its way: a pulse where its key goes.
  final bool pending;
  final VoidCallback? onTap;

  /// The Cards view (the full cards open on their question): a change shows the front again.
  final bool test;

  /// Room for the topic's label and three lines of title.
  static const height = 98.0;
  static const radius = 14.0;

  /// The bin a card graduates at, when the board does not say (the platform's default).
  static const graduationBin = 8;

  /// The dark shade at the art's foot, under three lines of title.
  static const _shadeHeight = 70.0;
  static const graduatedKey = 'theory-deck-tile-graduated';
  static const keyPlaceholderKey = 'theory-deck-tile-key-placeholder';
  static const backKey = 'theory-deck-tile-back';
  static const topicKey = 'theory-deck-tile-topic';
  static const artKey = 'theory-deck-tile-art';

  static String tileKey(int id) => 'theory-deck-tile-$id';

  /// How strongly a card's tile takes its topic's colours: faint in the first bins, more with
  /// every bin, the full colours once graduated (as a symbol's tile).
  static double strength(CourseStep step) {
    if (step.graduated) return 1;
    const steps = graduationBin - 1;
    return 0.14 + 0.46 * ((step.leitnerBin - 1).clamp(0, steps) / steps);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topic = TheoryCardTopic.of(step.category);
    final look = _Look.of(theme, topic, step);
    final label = topic.label(AppLocalizations.of(context)!);
    return CardTile(
      key: ValueKey<String>(tileKey(step.id)),
      identity: (step.id, test),
      radius: radius,
      front: _side(theme, look, label, _foot(theme, look, step.title, lines: 3)),
      back: KeyedSubtree(key: const ValueKey<String>(backKey), child: _side(theme, look, label, _keyFoot(theme, look))),
      onTap: onTap,
    );
  }

  /// A side: the art at the card's strength, the topic's label at the top, [foot] at the bottom.
  Widget _side(ThemeData theme, _Look look, String label, Widget foot) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: look.fill),
        Opacity(
          key: const ValueKey<String>(artKey),
          opacity: look.strength,
          child: TheoryCardArt(seed: step.id, topic: TheoryCardTopic.of(step.category)),
        ),
        // Light text stands on a shade that darkens whatever art is under it.
        if (look.lightText)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _shadeHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0x00000000),
                    Colors.black.withValues(alpha: 0.5 * look.strength),
                    Colors.black.withValues(alpha: 0.85 * look.strength),
                  ],
                  stops: const [0, 0.4, 1],
                ),
              ),
            ),
          ),
        Positioned(
          left: 7,
          right: step.graduated ? 32 : 7,
          top: 7,
          child: Align(alignment: Alignment.topLeft, child: _topicLabel(theme, look, label)),
        ),
        if (step.graduated) const Positioned(top: 6, right: 6, child: _MasteredBadge()),
        Positioned(left: 9, right: 9, bottom: 8, child: foot),
      ],
    );
  }

  TextStyle _footStyle(ThemeData theme, _Look look) => (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
        fontWeight: FontWeight.w700,
        height: 1.15,
        color: look.text,
        shadows: look.lightText ? const [Shadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 1))] : null,
      );

  Widget _foot(ThemeData theme, _Look look, String text, {required int lines}) =>
      Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: _footStyle(theme, look));

  /// The back's foot: the key on one line, shrunk to fit (a pulse while it is on its way; the
  /// title when the card has no key).
  Widget _keyFoot(ThemeData theme, _Look look) {
    if (pending) {
      return Align(
        alignment: Alignment.bottomLeft,
        child: LearnPulsingPlaceholder(
          builder: (context, fill) => Container(
            key: const ValueKey<String>(keyPlaceholderKey),
            width: 60,
            height: 22,
            decoration: BoxDecoration(color: theme.colorScheme.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(8)),
            foregroundDecoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
          ),
        ),
      );
    }
    final text = card?.content.key ?? '';
    if (text.isEmpty) return _foot(theme, look, step.title, lines: 3);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.bottomLeft,
      child: Text(text, maxLines: 1, style: _footStyle(theme, look).copyWith(fontSize: 18, height: 1.2)),
    );
  }

  /// The topic ("Sounds") on a quiet label of the card's surface colour, in the topic's ink.
  Widget _topicLabel(ThemeData theme, _Look look, String label) {
    return DecoratedBox(
      key: const ValueKey<String>(topicKey),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2, letterSpacing: 0.2, color: look.ink),
          ),
        ),
      ),
    );
  }
}

/// A tile's colours at its card's strength.
class _Look {
  const _Look({required this.strength, required this.fill, required this.lightText, required this.text, required this.ink});

  /// How much of the topic's colours shows ([TheoryDeckTile.strength]).
  final double strength;

  /// Under the art: the topic's ground laid over the card's surface, as strong as [strength].
  final Color fill;

  /// The foot's text is white (on a dark [fill]); else the surface's own ink.
  final bool lightText;
  final Color text;

  /// The topic's ink, for its label.
  final Color ink;

  static _Look of(ThemeData theme, TheoryCardTopic topic, CourseStep step) {
    final scheme = theme.colorScheme;
    final strength = TheoryDeckTile.strength(step);
    final fill = Color.alphaBlend(topic.palette.background.withValues(alpha: strength), scheme.surface);
    final light = fill.computeLuminance() <= 0.42;
    return _Look(
      strength: strength,
      fill: fill,
      lightText: light,
      text: light ? Colors.white : const Color(0xFF1B1B1F),
      ink: topic.ink(theme.brightness),
    );
  }
}

/// A graduated card's gold medal, on a quiet disc of the tile's surface; read out as "Mastered".
class _MasteredBadge extends StatelessWidget {
  const _MasteredBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: AppLocalizations.of(context)!.learnBinGroupMastered,
      child: Container(
        key: const ValueKey<String>(TheoryDeckTile.graduatedKey),
        width: 22,
        height: 22,
        decoration: BoxDecoration(shape: BoxShape.circle, color: theme.colorScheme.surface.withValues(alpha: 0.85)),
        child: const Icon(Icons.workspace_premium_rounded, size: 14, color: LeitnerBinChrome.masteredGold),
      ),
    );
  }
}

/// A tile's place while the board loads: the tile's size, pulsing.
class TheoryDeckTilePlaceholder extends StatelessWidget {
  const TheoryDeckTilePlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return LearnPulsingPlaceholder(
      builder: (context, fill) => Container(
        height: TheoryDeckTile.height,
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(TheoryDeckTile.radius)),
      ),
    );
  }
}
