import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';

class GrammarCatalogWideArticlePanel extends StatelessWidget {
  const GrammarCatalogWideArticlePanel({
    super.key,
    required this.theme,
    required this.colorScheme,
    required this.isLoadingArticle,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.nextFeatureInStep,
    required this.onOpenFeatureWide,
    required this.onPatchFavorite,
    required this.onPatchRead,
    required this.onReadingStopped,
    this.onReadMutationApplied,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;
  final bool isLoadingArticle;
  final GrammarArticle? article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final GrammarCatalogFeature? nextFeatureInStep;
  final void Function(GrammarCatalogFeature feature) onOpenFeatureWide;
  final void Function(int featureId, bool isFavorite) onPatchFavorite;
  final void Function(int featureId, bool read) onPatchRead;
  final Future<void> Function() onReadingStopped;
  final VoidCallback? onReadMutationApplied;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(0, 12, 12, 24),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      color: colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Builder(
          builder: (context) {
            if (isLoadingArticle && article == null) {
              return LearnPulsingPlaceholder(
                builder: (context, fill) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      learnPlaceholderBone(fill, width: 220, height: 22),
                      const SizedBox(height: 16),
                      learnPlaceholderBone(
                        fill,
                        width: double.infinity,
                        height: 12,
                      ),
                      const SizedBox(height: 8),
                      learnPlaceholderBone(
                        fill,
                        width: double.infinity,
                        height: 12,
                      ),
                      const SizedBox(height: 8),
                      learnPlaceholderBone(fill, width: 180, height: 12),
                      const SizedBox(height: 22),
                      learnPlaceholderBone(
                        fill,
                        width: double.infinity,
                        height: 12,
                      ),
                      const SizedBox(height: 8),
                      learnPlaceholderBone(fill, width: 240, height: 12),
                    ],
                  );
                },
              );
            }
            final art = article;
            if (art == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Article',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap a feature on the left to read the corresponding article in your native language.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                ],
              );
            }

            final feat = feature;
            final categoryLabel = feat != null
                ? grammarCatalogCategoryFromFeatureName(feat.name)
                : null;

            final cefrBg = feat != null
                ? grammarCatalogCefrPastelBg(feat.cefr, colorScheme)
                : colorScheme.surfaceContainerHighest;
            final cefrOnBg = feat != null
                ? grammarCatalogOnPastelBg(cefrBg, colorScheme)
                : colorScheme.onSurface;

            final nextInStep = nextFeatureInStep;

            final wideArticleColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Opacity(
                          opacity: art.articleRead ? 0.45 : 1,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (categoryLabel != null) ...[
                                Chip(
                                  avatar: Icon(
                                    grammarCatalogCategoryIcon(categoryLabel),
                                    size: 18,
                                  ),
                                  label: Text(categoryLabel),
                                ),
                              ],
                              Chip(
                                avatar: Icon(
                                  grammarCatalogCefrIcon(feat?.cefr ?? ''),
                                  size: 16,
                                  color: cefrOnBg,
                                ),
                                label: Text(feat?.cefr ?? ''),
                                backgroundColor: cefrBg,
                                labelStyle:
                                    theme.textTheme.labelSmall?.copyWith(
                                  color: cefrOnBg,
                                  fontWeight: FontWeight.w800,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        GrammarLemmaCarousel(
                          lemmas: taggedLemmas,
                          isLoading: isLoadingTaggedLemmas,
                          learningLanguageCode: learningLanguageCode,
                          nativeLanguageCode: nativeLanguageCode,
                        ),
                        const SizedBox(height: 10),
                        GrammarArticleHeading(
                          title: art.headingTitle(feat),
                          description: art.description,
                          hasBody: art.hasBody,
                        ),
                        if (art.hasBody) ...[
                          const SizedBox(height: 10),
                          GrammarArticleMarkdownBody(
                            data: art.text,
                          ),
                        ],
                        GrammarArticleActionsBar(
                          article: art,
                          feature: feat,
                          nextFeature: nextInStep,
                          onGoToNextArticle: nextInStep != null
                              ? () => onOpenFeatureWide(nextInStep)
                              : null,
                          onFavoriteChanged: feat != null
                              ? (v) => onPatchFavorite(feat.id, v)
                              : null,
                          onReadChanged: feat != null
                              ? (v) => onPatchRead(feat.id, v)
                              : null,
                          onReadMutationApplied: onReadMutationApplied,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
            if (art.id <= 0 || !art.hasBody) {
              return wideArticleColumn;
            }
            return GrammarArticleReadHost(
              grammarArticleId: art.id,
              onReadingStopped: onReadingStopped,
              child: wideArticleColumn,
            );
          },
        ),
      ),
    );
  }
}
