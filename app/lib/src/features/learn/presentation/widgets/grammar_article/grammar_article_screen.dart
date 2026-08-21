import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_drawer_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_inline_drag_pop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class GrammarArticleScreen extends StatelessWidget {
  const GrammarArticleScreen({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.onDismiss,
    this.onReadingStopped,
    this.onFavoriteChanged,
    this.onReadChanged,
    this.onReadMutationApplied,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final VoidCallback onDismiss;
  final VoidCallback? onReadingStopped;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final title = article.headingTitle(feature);
    final categoryLabel = feature == null
        ? ''
        : grammarCatalogCategoryFromFeatureName(feature!.name);
    final body = GrammarArticleDrawerView(
      article: article,
      feature: feature,
      taggedLemmas: taggedLemmas,
      isLoadingTaggedLemmas: false,
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
      isInlineNavigator: true,
      showHeadingTitle: false,
      onFavoriteChanged: onFavoriteChanged,
      onReadChanged: onReadChanged,
      onReadMutationApplied: onReadMutationApplied,
    );
    final hosted = article.id <= 0 || !article.hasBody
        ? body
        : GrammarArticleReadHost(
            grammarArticleId: article.id,
            onReadingStopped: onReadingStopped,
            child: body,
          );

    return LockScaffoldDrawerDrag(
      child: GrammarArticleInlineDragPop(
        onPop: onDismiss,
        child: Material(
          key: const ValueKey<String>('grammar-article-screen'),
          color: colorScheme.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      grammarCatalogCategoryIcon(categoryLabel),
                      size: 20,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    CircularHeaderActionButton(
                      icon: Icons.close_rounded,
                      onPressed: onDismiss,
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
                    ),
                  ],
                ),
              ),
              Expanded(child: hosted),
            ],
          ),
        ),
      ),
    );
  }
}
