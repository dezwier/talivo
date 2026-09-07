import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:flutter/material.dart';

/// Two-column layout: clause phrase (left, semibold) and explanation (right, body).
class GrammarBreakdownBulletsColumn extends StatelessWidget {
  const GrammarBreakdownBulletsColumn({
    super.key,
    required this.items,
    this.padding = const EdgeInsets.fromLTRB(12, 4, 12, 5),
  });

  final List<GrammarBreakdownItem> items;
  final EdgeInsets padding;

  static const double _columnGap = 12;

  /// Left column (clause / word group): right-aligned; share space with explanation.
  /// Slightly wider than 1:3 so longer phrases fit without wrapping as aggressively.
  static const int _firstColumnFlex = 3;
  static const int _secondColumnFlex = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phraseStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.onSurface,
    );
    final explanationStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.35,
    );

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: items
            .where(
              (e) => e.wordGroup.isNotEmpty || e.explanation.isNotEmpty,
            )
            .map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _twoColumnRow(
              clause: item.wordGroup,
              explanation: item.explanation,
              phraseStyle: phraseStyle,
              explanationStyle: explanationStyle,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _twoColumnRow({
    required String clause,
    required String explanation,
    required TextStyle? phraseStyle,
    required TextStyle? explanationStyle,
  }) {
    final clauseEmpty = clause.isEmpty;
    final explanationEmpty = explanation.isEmpty;

    if (clauseEmpty && !explanationEmpty) {
      return Text(explanation, style: explanationStyle);
    }
    if (explanationEmpty && !clauseEmpty) {
      return Text(clause, style: phraseStyle);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: _firstColumnFlex,
          child: Text(
            clause,
            style: phraseStyle,
            textAlign: TextAlign.right,
          ),
        ),
        const SizedBox(width: _columnGap),
        Expanded(
          flex: _secondColumnFlex,
          child: Text(explanation, style: explanationStyle),
        ),
      ],
    );
  }
}
