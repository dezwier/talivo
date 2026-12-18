import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A chapter's heading on the theory Cards tab: its topic ("Sounds") with its icon in the topic's
/// colour, its level, how many of its cards are learned and a chevron. A tap opens or folds the
/// chapter ([onTap]); [open] turns the chevron.
class TheoryCardsChapterHeader extends StatelessWidget {
  const TheoryCardsChapterHeader({super.key, required this.group, required this.open, required this.onTap});

  final TheoryDeckGroup group;
  final bool open;
  final VoidCallback onTap;

  static const height = 52.0;

  static String headerKey(TheoryDeckGroup group) => 'theory-cards-chapter-${group.key}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final material = MaterialLocalizations.of(context);
    final topic = TheoryCardTopic.of(group.category);
    final ink = topic.ink(theme.brightness);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      expanded: open,
      onTapHint: open ? material.expandedIconTapHint : material.collapsedIconTapHint,
      // A soft, rounded press inside the tab's margins (no grey bar across the screen).
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: InkWell(
          key: ValueKey<String>(headerKey(group)),
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          highlightColor: theme.colorScheme.onSurface.withValues(alpha: 0.05),
          splashColor: theme.colorScheme.onSurface.withValues(alpha: 0.06),
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: ink.withValues(alpha: 0.14)),
                    child: Icon(courseCategoryIcon(group.category), color: ink, size: 17),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            topic.label(l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(group.cefr,
                            style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${group.cards.length}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 340),
                    curve: Curves.easeInOutCubic,
                    child: Icon(Icons.expand_more_rounded, color: muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chapter heading's place while the board loads, pulsing.
class TheoryCardsChapterHeaderPlaceholder extends StatelessWidget {
  const TheoryCardsChapterHeaderPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: TheoryCardsChapterHeader.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: LearnPulsingPlaceholder(
          builder: (context, fill) => Row(
            children: [
              Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, color: fill)),
              const SizedBox(width: 10),
              Container(
                  width: 120,
                  height: 18,
                  decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6))),
            ],
          ),
        ),
      ),
    );
  }
}
