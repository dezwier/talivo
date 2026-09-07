import 'dart:async' show unawaited;

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Path-card article: intro, then each chapter, then sampled quizzes.
class GrammarArticlePagedView extends StatefulWidget {
  const GrammarArticlePagedView({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.onDismiss,
    this.quizOnly = false,
    this.quizSampleCount,
    this.markReadOnFinish = true,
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
  final bool quizOnly;
  final int? quizSampleCount;
  final bool markReadOnFinish;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;

  @override
  State<GrammarArticlePagedView> createState() =>
      _GrammarArticlePagedViewState();
}

class _GrammarArticlePagedViewState extends State<GrammarArticlePagedView> {
  late GrammarArticleChapterSplit _split;
  late List<GrammarArticleFlowPage> _pages;
  final Set<int> _solvedQuizPages = {};
  var _page = 0;
  var _finishing = false;

  int get _pageCount => _pages.length;

  bool get _isLastPage => _pageCount > 0 && _page >= _pageCount - 1;

  bool get _showContinue =>
      _pageCount > 1 || (widget.quizOnly && _pageCount > 0);

  bool get _allQuizPagesSolved {
    for (var i = 0; i < _pages.length; i++) {
      if (_pages[i].kind != GrammarArticleFlowKind.quiz) continue;
      if (!_solvedQuizPages.contains(i)) return false;
    }
    return true;
  }

  /// Quiz-only practice must include at least one solved quiz before Finish.
  bool get _canFinish {
    if (!_allQuizPagesSolved) return false;
    if (widget.quizOnly) return _pageCount > 0;
    return true;
  }

  bool _quizBlocksContinue(int page) {
    if (page < 0 || page >= _pages.length) return false;
    final flow = _pages[page];
    if (flow.kind != GrammarArticleFlowKind.quiz) return false;
    return !_solvedQuizPages.contains(page);
  }

  @override
  void initState() {
    super.initState();
    _resetForArticle();
  }

  @override
  void didUpdateWidget(covariant GrammarArticlePagedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id == widget.article.id &&
        oldWidget.quizOnly == widget.quizOnly &&
        oldWidget.quizSampleCount == widget.quizSampleCount &&
        identical(oldWidget.article.quiz, widget.article.quiz) &&
        oldWidget.article.text == widget.article.text &&
        oldWidget.article.headingTitle(oldWidget.feature) ==
            widget.article.headingTitle(widget.feature)) {
      return;
    }
    _resetForArticle();
  }

  void _resetForArticle() {
    _split = splitGrammarArticleChapters(
      widget.article.text,
      articleTitle: widget.article.headingTitle(widget.feature),
    );
    _pages = buildGrammarArticleFlowPages(
      split: _split,
      questions: widget.article.quiz.questions,
      sampleCount: widget.quizSampleCount ?? kGrammarArticleQuizSampleSize,
      quizOnly: widget.quizOnly,
    );
    _solvedQuizPages.clear();
    _page = 0;
    _finishing = false;
  }

  Future<void> _onContinue() async {
    if (_finishing) return;
    if (!_isLastPage) {
      _goToPage(_page + 1);
      return;
    }
    await _onFinish();
  }

  void _onBack() {
    if (_finishing) return;
    if (_page > 0) {
      _goToPage(_page - 1);
      return;
    }
    widget.onDismiss();
  }

  void _goToPage(int page) {
    if (page < 0 || page >= _pageCount || page == _page) return;
    setState(() => _page = page);
  }

  Widget _pageBody(int page, double buttonClearance) {
    if (page < 0 || page >= _pages.length) {
      return const SizedBox.shrink();
    }
    final flow = _pages[page];
    switch (flow.kind) {
      case GrammarArticleFlowKind.intro:
        return _IntroPage(
          article: widget.article,
          feature: widget.feature,
          taggedLemmas: widget.taggedLemmas,
          learningLanguageCode: widget.learningLanguageCode,
          nativeLanguageCode: widget.nativeLanguageCode,
          preamble: _split.preamble,
          bottomClearance: buttonClearance,
        );
      case GrammarArticleFlowKind.chapter:
        return _ChapterPage(
          markdown: flow.markdown ?? '',
          bottomClearance: buttonClearance,
        );
      case GrammarArticleFlowKind.quiz:
        final question = flow.question!;
        return GrammarArticleQuizPage(
          key: ValueKey<String>(
            'grammar-article-quiz-page-$page-${question.id}',
          ),
          question: question,
          articleTitle: widget.article.headingTitle(widget.feature),
          cefr: widget.feature?.cefr ?? '',
          alreadySolved: _solvedQuizPages.contains(page),
          onSolved: (_) {
            setState(() => _solvedQuizPages.add(page));
          },
          bottomClearance: buttonClearance,
        );
    }
  }

  Widget _shellForPage(int page, {required double buttonClearance}) {
    if (page < 0 || page >= _pages.length) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final isLastPage = page >= _pageCount - 1;
    final finishBlocked = isLastPage && !_canFinish;
    return KeyedSubtree(
      key: ValueKey<String>('grammar-article-shell-$page'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GrammarArticleTopBar(
            article: widget.article,
            feature: widget.feature,
            onDismiss: widget.onDismiss,
            onFavoriteChanged: widget.onFavoriteChanged,
            showMetaChips: _pages[page].kind == GrammarArticleFlowKind.intro,
          ),
          Expanded(
            child: Stack(
              children: [
                _pageBody(page, buttonClearance),
                if (_showContinue)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: SafeArea(
                      top: false,
                      child: Row(
                        children: [
                          HeaderChipButton(
                            key: page == _page
                                ? const ValueKey<String>(
                                    'grammar-article-chapter-back',
                                  )
                                : null,
                            icon: Icons.arrow_back_rounded,
                            onPressed: _finishing ? null : _onBack,
                            tooltip: MaterialLocalizations.of(context)
                                .backButtonTooltip,
                            size: kExerciseNextButtonHeight,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ExerciseNextButton(
                              onPressed: _finishing ||
                                      _quizBlocksContinue(page) ||
                                      finishBlocked
                                  ? null
                                  : _onContinue,
                              label: isLastPage
                                  ? l10n.grammarArticleFinish
                                  : l10n.grammarArticleContinue,
                              icon: isLastPage
                                  ? Icons.check
                                  : Icons.arrow_forward,
                              style: isLastPage
                                  ? FilledButton.styleFrom(
                                      backgroundColor:
                                          kGrammarArticleFavoriteGold,
                                      foregroundColor: const Color(0xFF3E2723),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onFinish() async {
    if (_finishing) return;
    // Practice / quiz-only sessions must actually be solved before completion.
    if (!_canFinish) return;
    setState(() => _finishing = true);
    widget.onReadChanged?.call(true);
    widget.onDismiss();
    if (!widget.markReadOnFinish || widget.article.id <= 0) return;
    CefrProgressProvider? cefrProgress;
    try {
      cefrProgress = context.read<CefrProgressProvider>();
    } on ProviderNotFoundException {
      cefrProgress = null;
    }
    unawaited(() async {
      await GrammarCatalogService.setArticleRead(
        grammarArticleId: widget.article.id,
        isRead: true,
      );
      widget.onReadMutationApplied?.call();
      cefrProgress?.refresh();
    }());
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final buttonClearance =
        _showContinue ? kExerciseNextButtonHeight + 32 + bottomInset : 24.0;

    return overlayDismissScope(
      enabled: true,
      onDismiss: _onBack,
      underlay: _page > 0
          ? _shellForPage(_page - 1, buttonClearance: buttonClearance)
          : null,
      child: _shellForPage(_page, buttonClearance: buttonClearance),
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
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GrammarArticleHeading(
            title: article.headingTitle(feature),
            description: article.description,
            hasBody: article.hasBody,
            largeTitle: true,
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
