import 'dart:async' show unawaited;

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapter_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_flow_progress.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_intro_page.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Path-card article: intro, then each chapter (revealed a step at a time)
/// with its quizzes after it, then the practice quizzes.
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

  /// Per page: the chapter's steps (null for intro and quiz pages).
  late List<GrammarArticleChapterSteps?> _chapterSteps;
  late int _chapterCount;

  /// Per chapter page: how many of its steps are on screen.
  final Map<int, int> _revealedSteps = {};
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
    _chapterSteps = [
      for (final page in _pages)
        page.kind == GrammarArticleFlowKind.chapter
            ? splitGrammarArticleChapterSteps(page.markdown ?? '')
            : null,
    ];
    _chapterCount =
        _chapterSteps.whereType<GrammarArticleChapterSteps>().length;
    _revealedSteps.clear();
    _solvedQuizPages.clear();
    _page = 0;
    _finishing = false;
    _revealFirstStep(0);
  }

  void _revealFirstStep(int page) {
    if (page < 0 || page >= _chapterSteps.length) return;
    if (_chapterSteps[page] == null) return;
    _revealedSteps.putIfAbsent(page, () => 1);
  }

  int _stepCount(int page) => _chapterSteps[page]?.steps.length ?? 0;

  int _revealedFor(int page) => _revealedSteps[page] ?? 0;

  /// The chapter on [page] still has steps to show.
  bool _hasMoreSteps(int page) {
    if (page < 0 || page >= _chapterSteps.length) return false;
    return _revealedFor(page) < _stepCount(page);
  }

  /// How much of [page] is done, for the progress bar.
  double _pageFill(int page) {
    final count = _stepCount(page);
    if (count > 0) return _revealedFor(page) / count;
    if (_pages[page].kind == GrammarArticleFlowKind.quiz) {
      return _solvedQuizPages.contains(page) ? 1 : 0.12;
    }
    return 1;
  }

  /// 1-based position of the chapter on [page] among the chapters.
  int _partNumber(int page) {
    var number = 0;
    for (var i = 0; i <= page && i < _chapterSteps.length; i++) {
      if (_chapterSteps[i] != null) number++;
    }
    return number;
  }

  Future<void> _onContinue() async {
    if (_finishing) return;
    if (_hasMoreSteps(_page)) {
      setState(() => _revealedSteps[_page] = _revealedFor(_page) + 1);
      return;
    }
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
    setState(() {
      _page = page;
      _revealFirstStep(page);
    });
  }

  Widget _pageBody(int page, double buttonClearance) {
    if (page < 0 || page >= _pages.length) {
      return const SizedBox.shrink();
    }
    final flow = _pages[page];
    switch (flow.kind) {
      case GrammarArticleFlowKind.intro:
        return GrammarArticleIntroPage(
          article: widget.article,
          feature: widget.feature,
          taggedLemmas: widget.taggedLemmas,
          learningLanguageCode: widget.learningLanguageCode,
          nativeLanguageCode: widget.nativeLanguageCode,
          preamble: _split.preamble,
          pages: _pages,
          bottomClearance: buttonClearance,
        );
      case GrammarArticleFlowKind.chapter:
        return GrammarArticleChapterPage(
          chapter: _chapterSteps[page]!,
          partNumber: _partNumber(page),
          partCount: _chapterCount,
          revealedSteps: _revealedFor(page),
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
    final isLastPage = page >= _pageCount - 1 && !_hasMoreSteps(page);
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
          if (_pageCount > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: GrammarArticleFlowProgress(
                kinds: [for (final p in _pages) p.kind],
                page: page,
                currentFill: _pageFill(page),
              ),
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
