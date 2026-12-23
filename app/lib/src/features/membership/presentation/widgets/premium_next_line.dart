import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Near the end of what is free: how far the learner is, and that what comes next takes Premium.
/// One quiet line; a tap opens Premium.
class PremiumNextLine extends StatelessWidget {
  const PremiumNextLine({
    super.key,
    required this.done,
    required this.total,
    required this.pack,
    required this.next,
    required this.onTap,
  });

  final int done;
  final int total;

  /// The free pack (`A1.1`) or Course level (`A1`), and the one after it.
  final String pack;
  final String next;
  final VoidCallback onTap;

  static const lineKey = 'premium-next-line';

  /// From this share of the pack on.
  static const from = 0.7;

  /// [child] with the line under it, while the learner is near the end but not through.
  static Widget under(
    Widget child, {
    required int done,
    required int total,
    required String pack,
    required String next,
    required VoidCallback onTap,
  }) {
    final shows = total > 0 && done < total && done / total >= from;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        if (shows) PremiumNextLine(done: done, total: total, pack: pack, next: next, onTap: onTap),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface.withValues(alpha: 0.65);
    return InkWell(
      key: const ValueKey<String>(lineKey),
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
        child: Row(
          children: [
            Icon(Icons.workspace_premium, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.premiumNextLine(done, total, pack, next),
                style: theme.textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}
