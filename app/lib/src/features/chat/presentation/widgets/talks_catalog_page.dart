import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

/// Full topic + article catalog opened from See all.
class TalksCatalogPage extends StatelessWidget {
  const TalksCatalogPage({
    super.key,
    required this.articles,
    required this.articlesLoading,
    required this.onSelectTopic,
    required this.onSelectArticle,
    required this.onAiPick,
    this.enabled = true,
  });

  final List<GrammarCatalogFeature> articles;
  final bool articlesLoading;
  final ValueChanged<TalkTopic> onSelectTopic;
  final ValueChanged<GrammarCatalogFeature> onSelectArticle;
  final VoidCallback onAiPick;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: [
        TalksTopicGrid(
          topics: kTalkTopics,
          onSelect: onSelectTopic,
          enabled: enabled,
        ),
        TalksArticlesSection(
          articles: articles,
          loading: articlesLoading,
          onSelect: onSelectArticle,
          onAiPick: onAiPick,
          enabled: enabled,
          grid: true,
        ),
      ],
    );
  }
}
