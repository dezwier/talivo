import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';

/// Session cards + Leitner chart skeleton while the Cards hub loads.
class LearnHubLoadingPlaceholder extends StatelessWidget {
  const LearnHubLoadingPlaceholder({super.key});

  static const keyName = 'learn-hub-loading-placeholder';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        return Column(
          key: const ValueKey<String>(keyName),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pulsingHubCard(
              scheme: scheme,
              height: LearnHubSessionCards.reviewHeight,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  learnPlaceholderBone(fill, width: 44, height: 44, radius: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        learnPlaceholderBone(
                          fill,
                          width: 160,
                          height: 16,
                        ),
                        const SizedBox(height: 8),
                        learnPlaceholderBone(fill, width: 120, height: 10),
                        const SizedBox(height: 12),
                        learnPlaceholderBone(
                          fill,
                          width: 108,
                          height: 32,
                          radius: 12,
                        ),
                      ],
                    ),
                  ),
                  learnPlaceholderBone(fill, width: 56, height: 56, radius: 28),
                ],
              ),
            ),
            const SizedBox(height: LearnHubSessionCards.gap),
            SizedBox(
              height: LearnHubSessionCards.rowMinHeight,
              child: Row(
                children: [
                  Expanded(child: _miniCard(scheme, fill)),
                  const SizedBox(width: LearnHubSessionCards.gap),
                  Expanded(child: _miniCard(scheme, fill)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: learnPlaceholderBone(fill, width: 96, height: 12),
              ),
            ),
            pulsingHubCard(
              scheme: scheme,
              height: 348,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 8; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: learnPlaceholderBone(
                        fill,
                        width: double.infinity,
                        height: 48.0 + (i % 4) * 36,
                        radius: 8,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _miniCard(ColorScheme scheme, Color fill) {
    return pulsingHubCard(
      scheme: scheme,
      height: LearnHubSessionCards.rowMinHeight,
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      child: Row(
        children: [
          learnPlaceholderBone(fill, width: 28, height: 28, radius: 8),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                learnPlaceholderBone(
                  fill,
                  width: double.infinity,
                  height: 12,
                ),
                const SizedBox(height: 6),
                learnPlaceholderBone(fill, width: 72, height: 9),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
