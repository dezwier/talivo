import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// + / − in a circle outline (Material icons) for subscribing to a public topic (not owned by viewer).
///
/// [compact] uses the same size and tint as settings/share icons in the filter sheet (17px).
/// When false (e.g. public topic rows in cards), slightly larger than [compact] (filter uses 17px).
class TopicSubscribeIconButton extends StatelessWidget {
  final bool userSubscribed;
  final bool isSubscribing;
  final VoidCallback onPressed;

  /// A premium pack the user cannot follow: a lock, whose tap opens Premium.
  final bool locked;

  /// When true, same visual weight as [FilterSheet] settings/share icons (17px, ~0.58/0.75 alpha).
  final bool compact;
  final double compactBoxSize;
  final double compactIconSize;

  const TopicSubscribeIconButton({
    super.key,
    required this.userSubscribed,
    required this.isSubscribing,
    required this.onPressed,
    this.locked = false,
    this.compact = true,
    this.compactBoxSize = 23,
    this.compactIconSize = 17,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final showLock = locked && !userSubscribed;
    final tooltip = showLock
        ? l10n.premiumPackLocked
        : userSubscribed
            ? l10n.topicsUnfollowLabel
            : l10n.topicsFollowLabel;
    final icon = showLock
        ? Icons.lock_outline
        : userSubscribed
            ? Icons.remove_circle_outline
            : Icons.add_circle_outline;
    final theme = Theme.of(context);
    final subtleColor = theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
    );

    if (compact) {
      return Tooltip(
        message: tooltip,
        child: Semantics(
          label: tooltip,
          button: true,
          child: isSubscribing
              ? SizedBox(
                  width: compactBoxSize,
                  height: compactBoxSize,
                  child: Center(
                    child: SizedBox(
                      width: compactIconSize - 2,
                      height: compactIconSize - 2,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: subtleColor,
                      ),
                    ),
                  ),
                )
              : InkResponse(
                  onTap: isSubscribing ? null : onPressed,
                  radius: 14,
                  containedInkWell: false,
                  child: Padding(
                    padding: const EdgeInsets.all(3.0),
                    child: Icon(
                      icon,
                      size: compactIconSize,
                      color: subtleColor,
                    ),
                  ),
                ),
        ),
      );
    }

    // Topic list rows: larger than filter (17px) but lighter than the previous 26px pass.
    final color = theme.colorScheme.onSurface.withValues(alpha: 0.62);

    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        button: true,
        child: isSubscribing
            ? SizedBox(
                width: 30,
                height: 30,
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  ),
                ),
              )
            : IconButton(
                onPressed: onPressed,
                icon: Icon(
                  icon,
                  size: 21,
                  color: color,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 30,
                  minHeight: 30,
                ),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
      ),
    );
  }
}
