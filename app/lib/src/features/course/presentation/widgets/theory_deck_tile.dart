import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One learned theory card in the Cards tab's grid (Theory mode): the card's art with its key on a
/// label (as on the card's front), its title, and its review bin. A tap opens the card ([onTap]).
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

  static const height = 152.0;
  static const bandHeight = 66.0;
  static const radius = 16.0;
  static const graduatedKey = 'theory-deck-tile-graduated';
  static const keyPlaceholderKey = 'theory-deck-tile-key-placeholder';

  static String tileKey(int id) => 'theory-deck-tile-$id';

  /// The tile's surface: white on the light background, a lifted grey on the dark one.
  static Color surface(ThemeData theme) =>
      theme.brightness == Brightness.dark ? theme.colorScheme.surfaceContainerHigh : theme.colorScheme.surface;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = TheoryCardTopic.of(step.category).ink(theme.brightness);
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
                  TheoryCardArt(seed: step.id),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 8,
                    child: Align(alignment: Alignment.bottomLeft, child: _keyLabel(theme, ink)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                    ),
                    const Spacer(),
                    _BinLabel(bin: step.leitnerBin, graduated: step.graduated),
                  ],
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
          width: 64,
          height: 28,
          decoration: BoxDecoration(color: theme.colorScheme.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(10)),
          foregroundDecoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
    final text = cardKey;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 3, 10, 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.15, color: ink),
          ),
        ),
      ),
    );
  }
}

/// "Bin 3" with the bin's colour, or the gold "Mastered" of a graduated card.
class _BinLabel extends StatelessWidget {
  const _BinLabel({required this.bin, required this.graduated});

  final int bin;
  final bool graduated;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
    );
    if (graduated) {
      return Row(
        key: const ValueKey<String>(TheoryDeckTile.graduatedKey),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.workspace_premium_rounded, size: 16, color: LeitnerBinChrome.masteredGold),
          const SizedBox(width: 4),
          Text(l10n.learnBinGroupMastered, style: style),
        ],
      );
    }
    // Theory cards graduate on their own ([CourseStep.graduated]): no bin counts as mastered here.
    final fill = LeitnerBinChrome.fillForBin(bin, graduationBin: 1 << 20);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: fill, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(l10n.aboutBinLabel(bin), style: style),
      ],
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
