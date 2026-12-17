import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';

/// A hub card with a short stretch of a learning path: a [label] (where the learner is) over the
/// [stops] in path order, joined by a line. The whole card is one button ([onTap]: the whole
/// path); the stops themselves do not react.
class LearnHubPathStrip extends StatelessWidget {
  const LearnHubPathStrip({super.key, required this.label, required this.stops, this.onTap});

  final String label;
  final List<Widget> stops;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final line = scheme.onSurface.withValues(alpha: 0.18);
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 8),
          IgnorePointer(
            child: Row(
              children: [
                for (final (i, stop) in stops.indexed) ...[
                  if (i > 0) Expanded(child: Container(height: 3, color: line)),
                  stop,
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: learnHubCardDecoration(scheme),
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: content),
            ),
    );
  }
}
