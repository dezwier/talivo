import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A lesson's theory cards after its word exercises: one by one, each asked by its question
/// (then its explanation and front). Every answer goes to [onAnswer], for the lesson's own
/// completion; [onFinished] once the last card is done.
class LessonTheoryCardsView extends StatefulWidget {
  const LessonTheoryCardsView({
    super.key,
    required this.cards,
    required this.onAnswer,
    required this.onFinished,
    this.onDismiss,
  });

  /// Cards with a question, question first.
  final List<TheoryCard> cards;
  final ValueChanged<TheoryAnswer> onAnswer;
  final VoidCallback onFinished;
  final VoidCallback? onDismiss;

  static const dismissKey = 'lesson-theory-dismiss';

  @override
  State<LessonTheoryCardsView> createState() => _LessonTheoryCardsViewState();
}

class _LessonTheoryCardsViewState extends State<LessonTheoryCardsView> {
  late final CourseCardController _card = CourseCardController(
    recorder: (answer, kind) async => widget.onAnswer(answer),
  );
  int _index = 0;

  @override
  void initState() {
    super.initState();
    if (widget.cards.isNotEmpty) _card.show(widget.cards.first);
  }

  @override
  void dispose() {
    _card.dispose();
    super.dispose();
  }

  void _next() {
    if (_index + 1 < widget.cards.length) {
      setState(() => _index++);
      _card.show(widget.cards[_index]);
    } else {
      widget.onFinished();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final total = widget.cards.length;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                const SizedBox(width: CircularHeaderActionButton.size),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l10n.navCourse} (${_index + 1}/$total)',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                      fontSize: AppTypography.scaleFontSize(12),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.onDismiss != null)
                  CircularHeaderActionButton(
                    key: const ValueKey<String>(LessonTheoryCardsView.dismissKey),
                    icon: Icons.close_rounded,
                    onPressed: widget.onDismiss,
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  )
                else
                  const SizedBox(width: CircularHeaderActionButton.size),
              ],
            ),
          ),
          Expanded(
            child: total == 0
                ? const SizedBox.shrink()
                : TheoryCardFlow(key: ValueKey<int>(_index), controller: _card, onDone: _next),
          ),
        ],
      ),
    );
  }
}
