import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Side length of topic cards in the For you carousel.
const double kTalksTopicCardSize = 188;

/// Extra list height so [LearnHubTileChrome.shadow] is not clipped.
const double kTalksCardShadowPad = 10;

class TalksTopicCard extends StatelessWidget {
  const TalksTopicCard({
    super.key,
    required this.topic,
    required this.onTap,
    this.size = kTalksTopicCardSize,
  });

  final TalkTopic topic;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: size,
      height: size,
      child: LearnHubTileChrome.clip(
        border: LearnHubTileChrome.outline(
          Theme.of(context).colorScheme,
          enabled: onTap != null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  topic.assetPath,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  width: size,
                  height: size,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x33000000),
                        Color(0xCC1A1A1A),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topic.categoryLabel(l10n).toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.86),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        topic.title(l10n),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                      ),
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chevron_right_rounded,
                            color: ChatStyle.greenDeep,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TalksTopicCarousel extends StatelessWidget {
  const TalksTopicCarousel({
    super.key,
    required this.topics,
    required this.onSelect,
    this.enabled = true,
  });

  final List<TalkTopic> topics;
  final ValueChanged<TalkTopic> onSelect;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kTalksTopicCardSize + kTalksCardShadowPad,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
        itemCount: topics.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final topic = topics[index];
          return TalksTopicCard(
            topic: topic,
            onTap: enabled ? () => onSelect(topic) : null,
          );
        },
      ),
    );
  }
}

class TalksTopicGrid extends StatelessWidget {
  const TalksTopicGrid({
    super.key,
    required this.topics,
    required this.onSelect,
    this.enabled = true,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 8),
  });

  final List<TalkTopic> topics;
  final ValueChanged<TalkTopic> onSelect;
  final bool enabled;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = (constraints.maxWidth - 12) / 2;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final topic in topics)
                TalksTopicCard(
                  topic: topic,
                  size: size,
                  onTap: enabled ? () => onSelect(topic) : null,
                ),
            ],
          );
        },
      ),
    );
  }
}
