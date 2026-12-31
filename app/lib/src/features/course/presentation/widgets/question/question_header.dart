import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_motion.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/reading_help.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What kind of question this is ("Pick one", "Fill the gap", ...), with its icon, in gold.
class QuestionKindLabel extends StatelessWidget {
  const QuestionKindLabel({super.key, required this.payload});

  final QuestionPayload payload;

  static const labelKey = 'question-kind-label';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (icon, label) = switch (payload) {
      McqPayload() => (Icons.touch_app_rounded, l10n.questionKindPick),
      ClosePayload() => (Icons.edit_rounded, l10n.questionKindFill),
      MatchPayload() => (Icons.link_rounded, l10n.questionKindMatch),
      OrderPayload() => (Icons.swap_horiz_rounded, l10n.questionKindOrder),
    };
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
          color: kQuestionSelectGold,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        );
    return Row(
      key: const ValueKey<String>(labelKey),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: kQuestionSelectGold),
        const SizedBox(width: 6),
        Flexible(child: Text(label.toUpperCase(), style: style, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// "🔥 3 in a row": first-try right answers in a row. Shows from 2 on and pops each time it
/// grows. [compact] is the lesson header's form: the flame and the number only.
class QuestionStreakBadge extends StatelessWidget {
  const QuestionStreakBadge({super.key, required this.streak, this.compact = false});

  final int streak;
  final bool compact;

  static const badgeKey = 'question-streak';

  @override
  Widget build(BuildContext context) {
    if (streak < 2) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return QuestionFeedback(
      popTick: streak,
      child: Semantics(
        label: AppLocalizations.of(context)!.questionStreak(streak),
        excludeSemantics: compact,
        child: DecoratedBox(
        key: const ValueKey<String>(badgeKey),
        decoration: BoxDecoration(
          color: Colors.deepOrange.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Text(
            compact ? '🔥 $streak' : '🔥 ${AppLocalizations.of(context)!.questionStreak(streak)}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: Colors.deepOrange.shade300,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// The row above the question: its kind on the left, the lesson's streak (if any) on the right,
/// then the reading help's switch on a card that has readings.
/// Always as tall, so the card does not grow when the streak shows up.
class QuestionHeader extends StatelessWidget {
  const QuestionHeader({super.key, required this.payload, this.streak});

  final QuestionPayload payload;

  /// Null outside a lesson: no streak.
  final int? streak;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 26,
      child: Row(
        children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: QuestionKindLabel(payload: payload))),
          if (streak != null) QuestionStreakBadge(streak: streak!),
          if (ReadingHelp.available(context)) ...[const SizedBox(width: 8), const ReadingHelpToggle()],
        ],
      ),
    );
  }
}
