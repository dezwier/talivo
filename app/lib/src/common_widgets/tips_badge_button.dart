import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Compact pill control used in Learn/Create headers to start the screen tutorial.
class TipsBadgeButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String? tooltip;

  const TipsBadgeButton({
    super.key,
    required this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final foreground = colorScheme.onSurface.withValues(alpha: 0.78);
    final label = AppLocalizations.of(context)!.commonTips;

    final badge = Material(
      color: colorScheme.surface,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onPressed,
        customBorder: const StadiumBorder(),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
          decoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(
                color: colorScheme.outline.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 16,
                color: foreground,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Tooltip(
      message: tooltip ?? label,
      child: badge,
    );
  }
}
