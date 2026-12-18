import 'package:flutter/material.dart';

/// A level's heading on the theory Cards tab ("A1", its learned cards, a chevron): a tap opens or
/// folds the level's topics ([onTap]). [open] turns the chevron.
class TheoryCardsLevelHeader extends StatelessWidget {
  const TheoryCardsLevelHeader({
    super.key,
    required this.cefr,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final String cefr;

  /// The level's learned cards.
  final int count;
  final bool open;
  final VoidCallback onTap;

  static const height = 52.0;

  static String headerKey(String cefr) => 'theory-cards-level-$cefr';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final material = MaterialLocalizations.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      expanded: open,
      onTapHint: open ? material.expandedIconTapHint : material.collapsedIconTapHint,
      child: InkWell(
        key: ValueKey<String>(headerKey(cefr)),
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text(cefr, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                // A hairline to the count: the level's line across the tab.
                Expanded(child: Divider(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6))),
                const SizedBox(width: 10),
                Text(
                  '$count',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more_rounded, color: muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
