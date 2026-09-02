import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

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
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            l10n.talksRecommended,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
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
