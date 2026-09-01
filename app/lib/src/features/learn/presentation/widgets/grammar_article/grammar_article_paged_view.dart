import 'dart:async' show unawaited;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz_page.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// True when [a] and [b] are the same quiz bank, even if the wrapper is new.
///
/// Catalog Practice overlays wrap questions in a fresh [GrammarArticleQuiz]
/// on every parent rebuild (keyboard, SafeArea, favorite). Identity-only
/// comparison would wipe solved pages and lock Finish.
bool _sameQuizQuestions(GrammarArticleQuiz a, GrammarArticleQuiz b) {
  if (identical(a, b) || identical(a.questions, b.questions)) return true;
  final aQuestions = a.questions;
  final bQuestions = b.questions;
  if (aQuestions.length != bQuestions.length) return false;
  for (var i = 0; i < aQuestions.length; i++) {
    if (aQuestions[i].id != bQuestions[i].id) return false;
  }
  return true;
}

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
        _sameQuizQuestions(oldWidget.article.quiz, widget.article.quiz) &&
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

    return _ChapterBackEdgeSwipe(
      enabled: true,
      onBack: _onBack,
      previous: _page > 0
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

/// Left-edge swipe: current chapter follows the finger. Release early to cancel.
class _ChapterBackEdgeSwipe extends StatefulWidget {
  const _ChapterBackEdgeSwipe({
    required this.enabled,
    required this.onBack,
    required this.child,
    this.previous,
  });

  final bool enabled;
  final VoidCallback onBack;
  final Widget child;
  final Widget? previous;

  @override
  State<_ChapterBackEdgeSwipe> createState() => _ChapterBackEdgeSwipeState();
}

class _ChapterBackEdgeSwipeState extends State<_ChapterBackEdgeSwipe>
    with SingleTickerProviderStateMixin {
  static const _edgeWidth = 28.0;
  static const _distanceFraction = 0.4;

  double _visualDx = 0;
  double _snapFrom = 0;
  double _snapTo = 0;
  var _fromEdge = false;
  var _commitOnSnapEnd = false;
  late AnimationController _snapController;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _snapController.addListener(_onSnapTick);
    _snapController.addStatusListener(_onSnapStatus);
  }

  void _onSnapTick() {
    if (!mounted) return;
    setState(() {
      final t = Curves.easeOutCubic.transform(_snapController.value);
      _visualDx = lerpDouble(_snapFrom, _snapTo, t) ?? 0;
    });
  }

  void _onSnapStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_commitOnSnapEnd) return;
    _commitOnSnapEnd = false;
    _visualDx = 0;
    widget.onBack();
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.removeStatusListener(_onSnapStatus);
    _snapController.dispose();
    super.dispose();
  }

  double _maxDx(BuildContext context) => MediaQuery.sizeOf(context).width;

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  void _stopSnap() {
    if (_snapController.isAnimating) {
      _snapController.stop();
    }
    _commitOnSnapEnd = false;
  }

  void _animateTo(double target, {required bool commit}) {
    _snapFrom = _visualDx;
    _snapTo = target;
    if ((_snapFrom - _snapTo).abs() < 0.5) {
      if (commit) {
        _visualDx = 0;
        widget.onBack();
      }
      return;
    }
    final w = _maxDx(context);
    final ms = (240 * (_snapFrom - _snapTo).abs() / w).round().clamp(120, 360);
    _commitOnSnapEnd = commit;
    _snapController.duration = Duration(milliseconds: ms);
    _snapController
      ..reset()
      ..forward();
  }

  void _snapBack() {
    if (_visualDx <= 0) return;
    _animateTo(0, commit: false);
  }

  void _completeBack() {
    _animateTo(_maxDx(context), commit: true);
  }

  void _handleEnd(DragEndDetails details) {
    if (!_fromEdge) {
      return;
    }
    final width = _maxDx(context);
    final farEnough = _visualDx > width * _distanceFraction;
    if (farEnough) {
      _completeBack();
    } else {
      _snapBack();
    }
    _fromEdge = false;
  }

  void _handleCancel() {
    _fromEdge = false;
    if (_visualDx > 0) {
      _snapBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final maxDx = _maxDx(context);
    final sign = _rtl ? -1.0 : 1.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.previous != null)
          Positioned.fill(
            child: Offstage(
              offstage: _visualDx <= 0,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: IgnorePointer(child: widget.previous),
              ),
            ),
          ),
        Positioned.fill(
          child: Transform.translate(
            offset: Offset(sign * _visualDx, 0),
            child: GestureDetector(
              dragStartBehavior: DragStartBehavior.start,
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (details) {
                _stopSnap();
                final x = details.localPosition.dx;
                _fromEdge = _rtl ? x >= maxDx - _edgeWidth : x <= _edgeWidth;
              },
              onHorizontalDragUpdate: (details) {
                if (!_fromEdge) return;
                _stopSnap();
                final d = details.primaryDelta ?? 0;
                if (_rtl) {
                  if (d < 0) {
                    setState(() {
                      _visualDx = (_visualDx - d).clamp(0.0, maxDx);
                    });
                  }
                } else if (d > 0) {
                  setState(() {
                    _visualDx = (_visualDx + d).clamp(0.0, maxDx);
                  });
                }
              },
              onHorizontalDragEnd: _handleEnd,
              onHorizontalDragCancel: _handleCancel,
              child: Material(
                elevation: _visualDx > 0 ? 8 : 0,
                color: Theme.of(context).colorScheme.surface,
                child: widget.child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
