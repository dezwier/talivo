import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_actions_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_meta_chips.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';

class GrammarArticleDrawerView extends StatefulWidget {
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
    this.nextFeature,
    this.onGoToNextArticle,
    this.onFavoriteChanged,
    this.onReadChanged,
    this.onReadMutationApplied,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController? scrollController;
  /// Sheet chrome (handle, top radius) vs full-page scroll in nested [Navigator] route.
  final bool isInlineNavigator;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;

  @override
  State<GrammarArticleDrawerView> createState() =>
      _GrammarArticleDrawerViewState();
}

class _GrammarArticleDrawerViewState extends State<GrammarArticleDrawerView> {
  late bool _articleRead;

  @override
  void initState() {
    super.initState();
    _articleRead = widget.article.articleRead;
  }

  @override
  void didUpdateWidget(covariant GrammarArticleDrawerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id != widget.article.id) {
      _articleRead = widget.article.articleRead;
    } else if (oldWidget.article.articleRead != widget.article.articleRead) {
      _articleRead = widget.article.articleRead;
    }
  }

  void _handleReadChanged(bool read) {
    setState(() => _articleRead = read);
    widget.onReadChanged?.call(read);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final scrollableArticleContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isInlineNavigator) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: GrammarArticleMetaChips(
              theme: theme,
              feature: widget.feature,
              isRead: _articleRead,
            ),
          ),
          const SizedBox(height: 12),
        ],
        GrammarLemmaCarousel(
          lemmas: widget.taggedLemmas,
          isLoading: widget.isLoadingTaggedLemmas,
          learningLanguageCode: widget.learningLanguageCode,
          nativeLanguageCode: widget.nativeLanguageCode,
        ),
        const SizedBox(height: 22),
        Text(
          widget.article.title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          widget.article.description,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        MarkdownBody(
          data: widget.article.text,
          selectable: true,
          styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
            p: theme.textTheme.bodyMedium?.copyWith(
              height: 1.7,
            ),
          ),
        ),
        GrammarArticleActionsBar(
          article: widget.article,
          feature: widget.feature,
          nextFeature: widget.nextFeature,
          onGoToNextArticle: widget.onGoToNextArticle,
          onFavoriteChanged: widget.onFavoriteChanged,
          onReadChanged: _handleReadChanged,
          onReadMutationApplied: widget.onReadMutationApplied,
        ),
        const SizedBox(height: 48),
      ],
    );

    if (widget.isInlineNavigator) {
      return SingleChildScrollView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: scrollableArticleContent,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;

        const sheetPadding = EdgeInsets.fromLTRB(16, 8, 16, 16);

        const borderRadius = BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        );

        final chipWrap = GrammarArticleMetaChips(
          theme: theme,
          feature: widget.feature,
          isRead: _articleRead,
        );

        final tagsAndChipsRow = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: chipWrap),
          ],
        );

        final articleBody = Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: borderRadius,
          ),
          child: SingleChildScrollView(
            controller: widget.scrollController,
            padding: sheetPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.isInlineNavigator) ...[
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                tagsAndChipsRow,
                const SizedBox(height: 10),
                scrollableArticleContent,
              ],
            ),
          ),
        );
        return articleBody;
      },
    );
  }
}
