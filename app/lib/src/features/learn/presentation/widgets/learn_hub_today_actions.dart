import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// One of today's lessons that is not the card's main button: Review, New or Practice.
class LearnHubTodayAction {
  const LearnHubTodayAction({
    required this.cellKey,
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    this.isStarting = false,
    this.countsRefreshing = false,
    this.tutorialKey,
  });

  /// On the cell's [InkWell].
  final String cellKey;
  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;

  /// Null: off (nothing to ask), greyed.
  final VoidCallback? onPressed;

  /// Its cards are loading: a loader in place of the copy.
  final bool isStarting;

  /// The counts reload: the copy pulses in place.
  final bool countsRefreshing;
  final Key? tutorialKey;
}

/// The bottom band of a today card: its other lessons side by side, under a hairline, split by
/// one, each a single tap target with its copy on one line each. The band is lighter than the card
/// above it, so the main button stays the focus.
class LearnHubTodayActions extends StatelessWidget {
  const LearnHubTodayActions({super.key, required this.actions});

  final List<LearnHubTodayAction> actions;

  static const minHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hairline = scheme.onSurface.withValues(alpha: 0.10);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.62),
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, action) in actions.indexed) ...[
              if (i > 0) VerticalDivider(width: 1, thickness: 1, color: hairline),
              Expanded(child: _TodayCell(action: action)),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayCell extends StatelessWidget {
  const _TodayCell({required this.action});

  final LearnHubTodayAction action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = action.onPressed != null && !action.isStarting;
    final lit = enabled || action.isStarting;
    final accent = lit ? LearnHubTileChrome.accent(action.tint) : scheme.onSurface.withValues(alpha: 0.30);
    final titleColor = enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);
    return RepaintBoundary(
      key: action.tutorialKey,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey<String>(action.cellKey),
          onTap: action.isStarting ? null : action.onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: LearnHubTodayActions.minHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                children: [
                  LearnHubIconWell(icon: action.icon, accent: accent, size: 32, iconSize: 17),
                  const SizedBox(width: 10),
                  Expanded(
                    child: action.isStarting
                        ? const HubInPlaceButtonLoader()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _OneLine(
                                child: HubInPlaceText(
                                  loading: action.countsRefreshing,
                                  text: action.title,
                                  maxLines: 1,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                    color: titleColor,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              _OneLine(
                                child: HubInPlaceText(
                                  loading: action.countsRefreshing,
                                  text: action.subtitle,
                                  maxLines: 1,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: titleColor.withValues(alpha: 0.6),
                                    height: 1.25,
                                    fontSize: AppTypography.scaleFontSize(11),
                                  ),
                                ),
                              ),
                            ],
                          ),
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

/// One line of a cell: a copy too long for the cell shrinks to fit rather than wrap or lose its
/// count, so the band keeps one height (and its skeleton's).
class _OneLine extends StatelessWidget {
  const _OneLine({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child);
}
