import 'dart:async' show unawaited;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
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
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  final VoidCallback? onReadMutationApplied;

  @override
  State<GrammarArticlePagedView> createState() =>
      _GrammarArticlePagedViewState();
}

class _GrammarArticlePagedViewState extends State<GrammarArticlePagedView> {
  late final GrammarArticleChapterSplit _split;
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

  bool get _canGoBack => _page > 0;

  @override
  void initState() {
    super.initState();
    _split = splitGrammarArticleChapters(
      widget.article.text,
      articleTitle: widget.article.headingTitle(widget.feature),
    );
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
    if (_finishing || !_canGoBack) return;
    _goToPage(_page - 1);
  }

  void _goToPage(int page) {
    if (page < 0 || page >= _pageCount || page == _page) return;
    setState(() => _page = page);
  }

  Widget _pageBody(int page, double buttonClearance) {
    if (page == 0) {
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
      markdown: _split.chapters[page - 1],
      bottomClearance: buttonClearance,
    );
  }

  Widget _shellForPage(int page, {required double buttonClearance}) {
    final l10n = AppLocalizations.of(context)!;
    final canGoBack = page > 0;
    final isLastPage = page >= _pageCount - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GrammarArticleTopBar(
          article: widget.article,
          feature: widget.feature,
          onDismiss: widget.onDismiss,
          onFavoriteChanged: widget.onFavoriteChanged,
          showMetaChips: page == 0,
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
                    child: canGoBack
                        ? Row(
                            children: [
                              SizedBox(
                                height: kExerciseNextButtonHeight,
                                width: kExerciseNextButtonHeight,
                                child: Tooltip(
                                  message: MaterialLocalizations.of(context)
                                      .backButtonTooltip,
                                  child: IconButton.outlined(
                                    key: page == _page
                                        ? const ValueKey<String>(
                                            'grammar-article-chapter-back',
                                          )
                                        : null,
                                    onPressed: _finishing ? null : _onBack,
                                    icon: const Icon(Icons.arrow_back_rounded),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ExerciseNextButton(
                                  onPressed: _finishing ? null : _onContinue,
                                  label: isLastPage
                                      ? l10n.grammarArticleFinish
                                      : l10n.grammarArticleContinue,
                                  icon: isLastPage
                                      ? Icons.check
                                      : Icons.arrow_forward,
                                ),
                              ),
                            ],
                          )
                        : ExerciseNextButton(
                            onPressed: _finishing ? null : _onContinue,
                            label: isLastPage
                                ? l10n.grammarArticleFinish
                                : l10n.grammarArticleContinue,
                            icon:
                                isLastPage ? Icons.check : Icons.arrow_forward,
                          ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final buttonClearance =
        _showContinue ? kExerciseNextButtonHeight + 32 + bottomInset : 24.0;

    return _ChapterBackEdgeSwipe(
      enabled: _canGoBack,
      onBack: _onBack,
      previous: _canGoBack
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
  static const _velocityThreshold = 400.0;

  double _dragTowardBack = 0;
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
    _dragTowardBack = 0;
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
        _dragTowardBack = 0;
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
      _dragTowardBack = 0;
      return;
    }
    final width = _maxDx(context);
    final v = details.primaryVelocity ?? 0;
    final fastEnough = _rtl ? v < -_velocityThreshold : v > _velocityThreshold;
    final farEnough =
        _visualDx > width * 0.22 || _dragTowardBack > width * 0.18;
    if (fastEnough || farEnough) {
      _completeBack();
    } else {
      _snapBack();
    }
    _dragTowardBack = 0;
    _fromEdge = false;
  }

  void _handleCancel() {
    _dragTowardBack = 0;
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
          Offstage(
            offstage: _visualDx <= 0,
            child: IgnorePointer(child: widget.previous),
          ),
        Transform.translate(
          offset: Offset(sign * _visualDx, 0),
          child: GestureDetector(
            dragStartBehavior: DragStartBehavior.start,
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (details) {
              _stopSnap();
              _dragTowardBack = 0;
              final x = details.localPosition.dx;
              _fromEdge = _rtl ? x >= maxDx - _edgeWidth : x <= _edgeWidth;
            },
            onHorizontalDragUpdate: (details) {
              if (!_fromEdge) return;
              _stopSnap();
              final d = details.primaryDelta ?? 0;
              if (_rtl) {
                if (d < 0) {
                  _dragTowardBack += -d;
                  setState(() {
                    _visualDx = (_visualDx - d).clamp(0.0, maxDx);
                  });
                }
              } else if (d > 0) {
                _dragTowardBack += d;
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
      ],
    );
  }
}
