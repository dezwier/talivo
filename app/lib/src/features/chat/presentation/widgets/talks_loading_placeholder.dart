import 'package:flutter/material.dart';

import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';

/// Hub skeleton shown while Talks conversations and articles load.
class TalksLoadingPlaceholder extends StatelessWidget {
  const TalksLoadingPlaceholder({super.key});

  static const keyName = 'talks-loading-placeholder';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        return Padding(
          key: const ValueKey<String>(keyName),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              pulsingHubCard(
                scheme: scheme,
                height: 188,
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    learnPlaceholderBone(fill, width: 140, height: 20),
                    const SizedBox(height: 10),
                    learnPlaceholderBone(
                      fill,
                      width: double.infinity,
                      height: 12,
                    ),
                    const Spacer(),
                    learnPlaceholderBone(
                      fill,
                      width: double.infinity,
                      height: 48,
                      radius: 12,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        learnPlaceholderBone(
                          fill,
                          width: 112,
                          height: 32,
                          radius: 10,
                        ),
                        const Spacer(),
                        learnPlaceholderBone(
                          fill,
                          width: 120,
                          height: 32,
                          radius: 999,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              pulsingHubCard(
                scheme: scheme,
                height: 72,
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Row(
                  children: [
                    learnPlaceholderBone(
                      fill,
                      width: 44,
                      height: 44,
                      radius: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          learnPlaceholderBone(
                            fill,
                            width: double.infinity,
                            height: 14,
                          ),
                          const SizedBox(height: 8),
                          learnPlaceholderBone(fill, width: 96, height: 10),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    learnPlaceholderBone(
                      fill,
                      width: 88,
                      height: 32,
                      radius: 12,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              learnPlaceholderBone(fill, width: 128, height: 14),
              const SizedBox(height: 10),
              SizedBox(
                height: kTalksTopicCardSize,
                child: Row(
                  children: [
                    Expanded(child: _squareCard(scheme, fill)),
                    const SizedBox(width: 12),
                    Expanded(child: _squareCard(scheme, fill)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              learnPlaceholderBone(fill, width: 148, height: 14),
              const SizedBox(height: 10),
              SizedBox(
                height: kTalksArticleCardHeight,
                child: Row(
                  children: [
                    Expanded(child: _articleCard(scheme, fill)),
                    const SizedBox(width: 12),
                    Expanded(child: _articleCard(scheme, fill)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _squareCard(ColorScheme scheme, Color fill) {
    return pulsingHubCard(
      scheme: scheme,
      height: kTalksTopicCardSize,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          learnPlaceholderBone(fill, width: 72, height: 10),
          const SizedBox(height: 10),
          learnPlaceholderBone(fill, width: double.infinity, height: 16),
          const SizedBox(height: 8),
          learnPlaceholderBone(fill, width: 88, height: 16),
          const Spacer(),
          Align(
            alignment: Alignment.bottomRight,
            child: learnPlaceholderBone(
              fill,
              width: 32,
              height: 32,
              radius: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _articleCard(ColorScheme scheme, Color fill) {
    return pulsingHubCard(
      scheme: scheme,
      height: kTalksArticleCardHeight,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          learnPlaceholderBone(fill, width: 28, height: 10),
          const SizedBox(height: 8),
          learnPlaceholderBone(fill, width: double.infinity, height: 14),
          const SizedBox(height: 8),
          learnPlaceholderBone(fill, width: double.infinity, height: 10),
          const Spacer(),
          Align(
            alignment: Alignment.bottomRight,
            child: learnPlaceholderBone(
              fill,
              width: 28,
              height: 28,
              radius: 14,
            ),
          ),
        ],
      ),
    );
  }
}
