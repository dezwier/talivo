import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One learned theory card in the Cards tab's grid (Theory mode): the card's art in its topic's
/// colours, fading into the tile, with its key on a quiet label (as on the card's front) and,
/// once graduated, a gold medal in its corner; under it the title. A tap opens the card ([onTap]).
class TheoryDeckTile extends StatelessWidget {
  const TheoryDeckTile({
    super.key,
    required this.step,
    required this.cardKey,
    required this.keyPending,
    required this.onTap,
  });

  final CourseStep step;

  /// The card's key (`č = ch`); null when it has none or it did not load.
  final String? cardKey;

  /// The key is on its way: a pulse where it goes.
  final bool keyPending;
  final VoidCallback onTap;

  /// The band and two lines of title: no room left over under a short one.
  static const height = 122.0;
  static const bandHeight = 66.0;
  static const radius = 16.0;

  /// The share of the band, at its foot, where the art fades into the tile.
  static const artFade = 0.55;
  static const graduatedKey = 'theory-deck-tile-graduated';
  static const keyPlaceholderKey = 'theory-deck-tile-key-placeholder';

  static String tileKey(int id) => 'theory-deck-tile-$id';

  /// The tile's surface: white on the light background, a lifted grey on the dark one.
  static Color surface(ThemeData theme) =>
      theme.brightness == Brightness.dark ? theme.colorScheme.surfaceContainerHigh : theme.colorScheme.surface;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topic = TheoryCardTopic.of(step.category);
    final ink = topic.ink(theme.brightness);
    return Material(
      key: ValueKey<String>(tileKey(step.id)),
      color: surface(theme),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5), width: 0.5),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: bandHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  TheoryCardArt(seed: step.id, topic: topic, fade: artFade),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 8,
                    child: Align(alignment: Alignment.bottomLeft, child: _keyLabel(theme, ink)),
                  ),
                  if (step.graduated) const Positioned(top: 8, right: 8, child: _MasteredBadge()),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                // Top-left; a large text size runs past the foot, clipped by the tile.
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Text(
                    step.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _keyLabel(ThemeData theme, Color ink) {
    if (keyPending) {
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
    final text = cardKey;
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
        width: 26,
        height: 26,
        decoration: BoxDecoration(shape: BoxShape.circle, color: theme.colorScheme.surface.withValues(alpha: 0.85)),
        child: const Icon(Icons.workspace_premium_rounded, size: 17, color: LeitnerBinChrome.masteredGold),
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
