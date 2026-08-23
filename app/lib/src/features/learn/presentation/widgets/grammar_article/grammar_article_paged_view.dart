import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_meta_chips.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Path-card article: intro page, then one markdown chapter at a time.
class GrammarArticlePagedView extends StatefulWidget {
  const GrammarArticlePagedView({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.onDismiss,
    this.onReadChanged,
    this.onReadMutationApplied,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final VoidCallback onDismiss;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;

  @override
  State<GrammarArticlePagedView> createState() =>
      _GrammarArticlePagedViewState();
}

class _GrammarArticlePagedViewState extends State<GrammarArticlePagedView> {
  late final PageController _pageController;
  late GrammarArticleChapterSplit _split;
  var _page = 0;
  var _finishing = false;

  int get _chapterCount => _split.chapters.length;

  /// Intro + each markdown chapter. Intro-only when there is no body.
  int get _pageCount => 1 + _chapterCount;

  bool get _isLastPage => _page >= _pageCount - 1;

  bool get _showContinue {
    if (_chapterCount == 0) return false;
    return true;
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _resetForArticle();
  }

  @override
  void didUpdateWidget(covariant GrammarArticlePagedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id == widget.article.id &&
        oldWidget.article.text == widget.article.text &&
        oldWidget.article.headingTitle(oldWidget.feature) ==
            widget.article.headingTitle(widget.feature)) {
      return;
    }
    _resetForArticle();
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _resetForArticle() {
    _split = splitGrammarArticleChapters(
      widget.article.text,
      articleTitle: widget.article.headingTitle(widget.feature),
    );
    _page = 0;
    _finishing = false;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _onContinue() async {
    if (_finishing) return;
    if (!_isLastPage) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    await _onFinish();
  }

  Future<void> _onFinish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    widget.onReadChanged?.call(true);
    widget.onDismiss();
    if (widget.article.id <= 0) return;
    unawaited(() async {
      await GrammarCatalogService.setArticleRead(
        grammarArticleId: widget.article.id,
        isRead: true,
      );
      widget.onReadMutationApplied?.call();
    }());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final buttonClearance = _showContinue
        ? kExerciseNextButtonHeight + 32 + bottomInset
        : 24.0;

    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _pageCount,
          onPageChanged: (index) => setState(() => _page = index),
          itemBuilder: (context, index) {
            if (index == 0) {
              return _IntroPage(
                article: widget.article,
                feature: widget.feature,
                taggedLemmas: widget.taggedLemmas,
                learningLanguageCode: widget.learningLanguageCode,
                nativeLanguageCode: widget.nativeLanguageCode,
                preamble: _split.preamble,
                bottomClearance: buttonClearance,
              );
            }
            return _ChapterPage(
              markdown: _split.chapters[index - 1],
              bottomClearance: buttonClearance,
            );
          },
        ),
        if (_showContinue)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: ExerciseNextButton(
                onPressed: _finishing ? null : _onContinue,
                label: _isLastPage
                    ? l10n.grammarArticleFinish
                    : l10n.grammarArticleContinue,
                icon: _isLastPage ? Icons.check : Icons.arrow_forward,
              ),
            ),
          ),
      ],
    );
  }
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.preamble,
    required this.bottomClearance,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final String preamble;
  final double bottomClearance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (article.headingTitle(feature).trim().isNotEmpty) ...[
            GrammarArticleHeading(
              title: article.headingTitle(feature),
              description: '',
              hasBody: true,
              largeTitle: true,
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: GrammarArticleMetaChips(
              theme: theme,
              feature: feature,
              isRead: article.articleRead,
            ),
          ),
          const SizedBox(height: 12),
          GrammarArticleHeading(
            title: '',
            description: article.description,
            hasBody: article.hasBody,
            showTitle: false,
          ),
          const SizedBox(height: 18),
          GrammarLemmaCarousel(
            lemmas: taggedLemmas,
            isLoading: false,
            learningLanguageCode: learningLanguageCode,
            nativeLanguageCode: nativeLanguageCode,
          ),
          if (preamble.isNotEmpty) ...[
            const SizedBox(height: 18),
            GrammarArticleMarkdownBody(data: preamble),
          ],
        ],
      ),
    );
  }
}

class _ChapterPage extends StatelessWidget {
  const _ChapterPage({
    required this.markdown,
    required this.bottomClearance,
  });

  final String markdown;
  final double bottomClearance;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      child: GrammarArticleMarkdownBody(data: markdown),
    );
  }
}
