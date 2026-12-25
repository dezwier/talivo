import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One learned theory card in the Cards tab's grid (Theory mode), a small card that turns
/// ([CardTile]). Its front: the card's art in its topic's colours, fading into the tile, with its
/// key on a quiet label (as on the card's front; not in the [test] view, where the key is to be
/// recalled) and, once graduated, a gold medal in its corner; under it the title. Its back
/// explains: the key and the rule. A tap opens the card ([onTap]).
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

  /// The step's card (its key, `č = ch`, and its rule); null when it did not load.
  final TheoryCard? card;

  /// The card is on its way: a pulse where its key goes.
  final bool pending;
  final VoidCallback onTap;
  final bool test;

  /// The band and three lines of title: three tiles stand across a phone.
  static const height = 138.0;
  static const bandHeight = 62.0;
  static const radius = 14.0;

  /// The share of the band, at its foot, where the art fades into the tile.
  static const artFade = 0.55;
  static const graduatedKey = 'theory-deck-tile-graduated';
  static const keyPlaceholderKey = 'theory-deck-tile-key-placeholder';
  static const backKey = 'theory-deck-tile-back';

  static String tileKey(int id) => 'theory-deck-tile-$id';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = TheoryCardTopic.of(step.category).ink(theme.brightness);
    return CardTile(
      key: ValueKey<String>(tileKey(step.id)),
      identity: (step.id, test),
      radius: radius,
      front: _front(theme, ink),
      back: _back(theme, ink),
      onTap: onTap,
    );
  }

  Widget _front(ThemeData theme, Color ink) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: bandHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              TheoryCardArt(seed: step.id, topic: TheoryCardTopic.of(step.category), fade: artFade),
              if (!test)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 6,
                  child: Align(alignment: Alignment.bottomLeft, child: _keyLabel(theme, ink)),
                ),
              if (step.graduated) const Positioned(top: 6, right: 6, child: _MasteredBadge()),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            // Top-left; a large text size runs past the foot, clipped by the tile.
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                step.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The explanation: the key, then as much of the rule as fits (the title while there is none).
  Widget _back(ThemeData theme, Color ink) {
    final cardKey = card?.content.key ?? '';
    // Plain text: the rule's code marks are dropped.
    final rule = (card?.content.rule ?? '').replaceAll('`', '').trim();
    return Padding(
      key: const ValueKey<String>(backKey),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cardKey.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  cardKey,
                  maxLines: 1,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.2, color: ink),
                ),
              ),
            ),
          Expanded(
            child: Text(
              rule.isEmpty ? step.title : rule,
              overflow: TextOverflow.fade,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.25, color: theme.colorScheme.onSurface.withValues(alpha: 0.8)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _keyLabel(ThemeData theme, Color ink) {
    if (pending) {
      return LearnPulsingPlaceholder(
        builder: (context, fill) => Container(
          key: const ValueKey<String>(keyPlaceholderKey),
          width: 60,
          height: 25,
          decoration: BoxDecoration(color: theme.colorScheme.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(8)),
          foregroundDecoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
    final text = card?.content.key;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    // Quiet: no shadow, the surface showing a little of the art, where the art already fades.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.2, color: ink.withValues(alpha: 0.9)),
          ),
        ),
      ),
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
