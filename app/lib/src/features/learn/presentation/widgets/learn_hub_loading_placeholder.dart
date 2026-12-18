import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_today_actions.dart';

/// The today card + Leitner chart skeleton while a learn hub loads, at their sizes: the today card
/// with its band of other lessons, as the Learn tab's ([LearnHubSessionCards]) or, given
/// [stripHeight], as a path card (the Course's).
class LearnHubLoadingPlaceholder extends StatelessWidget {
  const LearnHubLoadingPlaceholder({super.key, this.stripHeight});

  /// The height of the hub's path card, band included; null when the hub has none.
  final double? stripHeight;

  static const keyName = 'learn-hub-loading-placeholder';
  static const stripKey = 'learn-hub-loading-strip';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        final stripHeight = this.stripHeight;
        final main = stripHeight == null
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              learnPlaceholderBone(fill, width: 64, height: 20),
                              const SizedBox(height: 12),
                              learnPlaceholderBone(fill, width: 160, height: 22, radius: 6),
                              const SizedBox(height: 10),
                              learnPlaceholderBone(fill, width: 120, height: 12),
                            ],
                          ),
                        ),
                        learnPlaceholderBone(fill, width: 72, height: 72),
                      ],
                    ),
                    const Spacer(),
                    learnPlaceholderBone(fill, width: double.infinity, height: 46, radius: 12),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    learnPlaceholderBone(fill, width: 120, height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 5; i++) learnPlaceholderBone(fill, width: 40, height: 40, radius: 20),
                      ],
                    ),
                    learnPlaceholderBone(fill, width: double.infinity, height: 46, radius: 12),
                  ],
                ),
              );
        final height = stripHeight ?? LearnHubSessionCards.height;
        return Column(
          key: const ValueKey<String>(keyName),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KeyedSubtree(
              key: stripHeight == null ? null : const ValueKey<String>(stripKey),
              child: pulsingHubCard(
                scheme: scheme,
                height: height,
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: main),
                    Container(height: 1, color: scheme.onSurface.withValues(alpha: 0.08)),
                    SizedBox(
                      height: LearnHubTodayActions.minHeight,
                      child: Row(
                        children: [
                          Expanded(child: _bandCell(fill)),
                          Container(width: 1, color: scheme.onSurface.withValues(alpha: 0.08)),
                          Expanded(child: _bandCell(fill)),
                        ],
                      ),
                    ),
                  ],
                ),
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

  Widget _bandCell(Color fill) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          learnPlaceholderBone(fill, width: 32, height: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                learnPlaceholderBone(fill, width: double.infinity, height: 12),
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
