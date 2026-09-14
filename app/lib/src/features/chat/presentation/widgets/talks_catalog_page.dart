import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';

enum TalksCatalogKind { rolePlay, articles }

/// Full role-play or article catalog opened from See all.
class TalksCatalogPage extends StatelessWidget {
  const TalksCatalogPage({
    super.key,
    required this.kind,
    required this.articles,
    required this.articlesLoading,
    required this.onSelectTopic,
    required this.onSelectArticle,
    this.enabled = true,
    this.scrollController,
  });

  final TalksCatalogKind kind;
  final List<GrammarCatalogFeature> articles;
  final bool articlesLoading;
  final ValueChanged<TalkTopic> onSelectTopic;
  final ValueChanged<GrammarCatalogFeature> onSelectArticle;
  final bool enabled;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    if (kind == TalksCatalogKind.rolePlay) {
      return ListView(
        key: const ValueKey<String>('talks-catalog-list'),
        controller: scrollController,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        children: [
          TalksTopicGrid(
            topics: kTalkTopics,
            onSelect: onSelectTopic,
            enabled: enabled,
          ),
        ],
      );
    }
    return ListView(
      key: const ValueKey<String>('talks-catalog-list'),
      controller: scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: [
        TalksArticlesSection(
          articles: articles,
          loading: articlesLoading,
          onSelect: onSelectArticle,
          enabled: enabled,
          grid: true,
          showTitle: false,
        ),
      ],
    );
  }
}
