import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shows learn stop [stop]: its cards (a card closes the sheet and opens to read, [onOpenCard])
/// and, on the stop to go to next, a Learn button that closes the sheet and starts its New lesson
/// ([onLearn]).
Future<void> showCourseStopSheet(
  BuildContext context, {
  required CourseStop stop,
  required ValueChanged<CourseStep> onOpenCard,
  VoidCallback? onLearn,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => CourseStopSheet(
      stop: stop,
      onOpenCard: (step) {
        Navigator.of(sheetContext).pop();
        onOpenCard(step);
      },
      onLearn: onLearn == null
          ? null
          : () {
              Navigator.of(sheetContext).pop();
              onLearn();
            },
    ),
  );
}

class CourseStopSheet extends StatelessWidget {
  const CourseStopSheet({super.key, required this.stop, required this.onOpenCard, this.onLearn});

  final CourseStop stop;
  final ValueChanged<CourseStep> onOpenCard;

  /// Null: no Learn button (not the stop to go to next, or a lesson is on screen).
  final VoidCallback? onLearn;

  static const sheetKey = 'course-stop-sheet';
  static const learnKey = 'course-stop-learn';

  static String cardKey(int id) => 'course-stop-card-$id';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = TheoryCardTopic.of(stop.category).ink(theme.brightness);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: DecoratedBox(
        key: const ValueKey<String>(sheetKey),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkBackground : AppColors.lightBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: ink.withValues(alpha: 0.14)),
                      child: Icon(courseStopIcon(stop), color: ink, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            courseStopLabel(stop, l10n),
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.courseStopProgress(stop.deckCount, stop.cards.length),
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  children: [for (final step in stop.cards) _CardRow(step: step, onOpen: onOpenCard)],
                ),
              ),
              if (onLearn != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: FilledButton.icon(
                    key: const ValueKey<String>(learnKey),
                    onPressed: onLearn,
                    style: FilledButton.styleFrom(
                      backgroundColor: kCourseGooseDoneGreenDeep,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    icon: Icon(stop.needsPremium ? Icons.workspace_premium : Icons.play_arrow_rounded),
                    label: Text(stop.needsPremium ? l10n.premiumUnlock(stop.cefr) : l10n.courseStopLearn),
                  ),
                )
              else
                const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// One card of the stop: added (a gold check), new (an empty ring), taking Premium (a lock), or not made yet (a clock,
/// "Coming soon", not tappable).
class _CardRow extends StatelessWidget {
  const _CardRow({required this.step, required this.onOpen});

  final CourseStep step;
  final ValueChanged<CourseStep> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final soon = !step.hasCard;
    final added = step.hasCard && (step.inDeck || step.graduated);
    final (icon, color) = soon
        ? (Icons.schedule_rounded, muted.withValues(alpha: 0.6))
        : added
            ? (Icons.check_circle_rounded, kCourseGooseCurrentGoldDeep)
            : step.locked
                ? (Icons.lock_outline_rounded, muted)
                : (Icons.radio_button_unchecked_rounded, muted);
    return ListTile(
      key: ValueKey<String>(CourseStopSheet.cardKey(step.id)),
      enabled: !soon,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(icon, color: color),
      title: Text(
        courseStepLabel(step.title, step.name),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: soon ? Text(l10n.courseStopCardComingSoon) : null,
      trailing: soon ? null : Icon(Icons.chevron_right_rounded, color: muted),
      onTap: soon ? null : () => onOpen(step),
    );
  }
}
