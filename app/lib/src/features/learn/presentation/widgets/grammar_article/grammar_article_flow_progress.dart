import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';

/// One segment per lesson page: reading pages fill in the text colour,
/// quiz pages in gold, so the learner sees how far along they are and where
/// the checks come.
class GrammarArticleFlowProgress extends StatelessWidget {
  const GrammarArticleFlowProgress({
    super.key,
    required this.kinds,
    required this.page,
    required this.currentFill,
  });

  final List<GrammarArticleFlowKind> kinds;

  /// The page on screen.
  final int page;

  /// How much of the page on screen is done, 0 to 1.
  final double currentFill;

  static const double height = 6;

  @override
  Widget build(BuildContext context) {
    if (kinds.length < 2) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey<String>('grammar-article-flow-progress'),
      children: [
        for (var i = 0; i < kinds.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: _Segment(
              fill: i < page
                  ? 1
                  : i == page
                      ? currentFill.clamp(0.0, 1.0)
                      : 0,
              color: kinds[i] == GrammarArticleFlowKind.quiz
                  ? kGrammarArticleFavoriteGold
                  : scheme.onSurface.withValues(alpha: 0.82),
              track: scheme.onSurface.withValues(alpha: 0.1),
            ),
          ),
        ],
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.fill,
    required this.color,
    required this.track,
  });

  final double fill;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(GrammarArticleFlowProgress.height),
      child: SizedBox(
        height: GrammarArticleFlowProgress.height,
        child: ColoredBox(
          color: track,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: fill),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: value,
              child: ColoredBox(color: color),
            ),
          ),
        ),
      ),
    );
  }
}
