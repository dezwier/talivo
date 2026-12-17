import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';

/// A hub card with a short stretch of a learning path: a [label] (where the learner is) over the
/// [stops] in path order, each in an equal slot with its name from [labels] under it, joined by a
/// line through the stops' middles. The whole card is one button ([onTap]: the whole path); the
/// stops themselves do not react.
class LearnHubPathStrip extends StatelessWidget {
  const LearnHubPathStrip({
    super.key,
    required this.label,
    required this.stops,
    this.labels,
    this.hereIndex = -1,
    this.stopHeight = 52,
    this.onTap,
  });

  final String label;
  final List<Widget> stops;

  /// A name per stop, under it; none when null.
  final List<String>? labels;

  /// The stop to do next, its name in bold; -1 for none.
  final int hereIndex;

  /// The height of the stops' row: each stop is centred in it, the line runs through its middle.
  final double stopHeight;

  final VoidCallback? onTap;

  static const _labelSize = 11.0;
  static const _labelLineHeight = 1.15;

  /// The room under the stops for their names: two lines.
  static const labelHeight = 2 * _labelSize * _labelLineHeight + 1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final line = Container(height: 3, color: scheme.onSurface.withValues(alpha: 0.18));
    final labels = this.labels;
    final last = stops.length - 1;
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, stop) in stops.indexed)
                  Expanded(
                    child: Column(
                      children: [
                        SizedBox(
                          height: stopHeight,
                          child: Row(
                            children: [
                              Expanded(child: i > 0 ? line : const SizedBox()),
                              stop,
                              Expanded(child: i < last ? line : const SizedBox()),
                            ],
                          ),
                        ),
                        if (labels != null && i < labels.length) ...[
                          const SizedBox(height: 4),
                          // Two lines' room for every name, so the strip keeps one height.
                          SizedBox(
                            height: labelHeight,
                            child: Text(
                              labels[i],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: i == hereIndex ? FontWeight.w700 : FontWeight.w500,
                                color: i == hereIndex ? scheme.onSurface : scheme.onSurfaceVariant,
                                fontSize: _labelSize,
                                height: _labelLineHeight,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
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
