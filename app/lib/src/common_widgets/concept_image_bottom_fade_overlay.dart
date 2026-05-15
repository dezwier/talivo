import 'package:flutter/material.dart';

/// Soft gradient at the bottom of concept images (dictionary cards, discovery summary).
class ConceptImageBottomFadeOverlay extends StatelessWidget {
  const ConceptImageBottomFadeOverlay({super.key, this.fadeColor});

  final Color? fadeColor;

  /// Fraction of image height covered by the fade (matches dictionary cards).
  static const double fadePortion = 0.1;

  static const List<double> _fadeStopFactors = [
    0.0,
    0.10,
    0.2333,
    0.3667,
    0.50,
    0.6333,
    0.7667,
    0.88,
    0.9667,
    1.0,
  ];

  static List<double> fadeStops() =>
      _fadeStopFactors.map((factor) => factor * fadePortion).toList(growable: false);

  @override
  Widget build(BuildContext context) {
    final color = fadeColor ?? Theme.of(context).colorScheme.surface;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              color,
              color.withValues(alpha: 0.96),
              color.withValues(alpha: 0.86),
              color.withValues(alpha: 0.70),
              color.withValues(alpha: 0.50),
              color.withValues(alpha: 0.32),
              color.withValues(alpha: 0.18),
              color.withValues(alpha: 0.08),
              color.withValues(alpha: 0.02),
              color.withValues(alpha: 0),
            ],
            stops: fadeStops(),
          ),
        ),
      ),
    );
  }
}
