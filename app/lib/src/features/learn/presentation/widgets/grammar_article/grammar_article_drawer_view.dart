import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_meta_chips.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';

/// Full-article scroll body (catalog / dictionary). No favorite or read actions.
class GrammarArticleDrawerView extends StatelessWidget {
  const GrammarArticleDrawerView({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.scrollController,
    this.isInlineNavigator = false,
    this.showHeadingTitle = true,
    this.showMetaChips = true,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController? scrollController;

  /// Sheet chrome vs full-page scroll in [GrammarArticleScreen].
  final bool isInlineNavigator;
  final bool showHeadingTitle;

  /// When false, CEFR/category chips live in the header instead.
  final bool showMetaChips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final articleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMetaChips) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: GrammarArticleMetaChips(
              theme: theme,
              feature: feature,
              isRead: article.articleRead,
            ),
          ),
          const SizedBox(height: 12),
        ],
        GrammarLemmaCarousel(
          lemmas: taggedLemmas,
          isLoading: isLoadingTaggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
        ),
        const SizedBox(height: 22),
        GrammarArticleHeading(
          title: article.headingTitle(feature),
          description: article.description,
          hasBody: article.hasBody,
          showTitle: showHeadingTitle,
        ),
        if (article.hasBody) ...[
          const SizedBox(height: 10),
          GrammarArticleMarkdownBody(
            data: article.text,
          ),
        ],
        const SizedBox(height: 48),
      ],
    );

    if (isInlineNavigator) {
      return SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: articleColumn,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;

        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                articleColumn,
              ],
            ),
          ),
        );
      },
    );
  }
}
