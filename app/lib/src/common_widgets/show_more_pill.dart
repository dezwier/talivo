import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// The small rounded "Show more" / "Show less" button under a list, with a spinner
/// while more items load.
class ShowMorePill extends StatelessWidget {
  const ShowMorePill({
    super.key,
    required this.onTap,
    required this.showLess,
    this.loading = false,
  });

  final VoidCallback onTap;

  /// Label "Show less" instead of "Show more".
  final bool showLess;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final muted = colorScheme.onSurface.withValues(alpha: 0.7);
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: loading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: muted,
                  ),
                )
              : Text(
                  showLess ? l10n.topicsShowLess : l10n.topicsShowMore,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: muted,
                      ),
                ),
        ),
      ),
    );
  }
}
