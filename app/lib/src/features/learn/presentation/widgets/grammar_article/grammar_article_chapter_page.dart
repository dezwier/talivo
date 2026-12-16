import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One chapter of a paged lesson: a "Part n of m" label, the chapter title,
/// and its steps, shown up to [revealedSteps]. Each newly shown step fades
/// in and is scrolled into view, so the chapter reads as a few short beats
/// rather than one wall of text.
class GrammarArticleChapterPage extends StatefulWidget {
  const GrammarArticleChapterPage({
    super.key,
    required this.chapter,
    required this.partNumber,
    required this.partCount,
    required this.revealedSteps,
    required this.bottomClearance,
  });

  final GrammarArticleChapterSteps chapter;
  final int partNumber;
  final int partCount;
  final int revealedSteps;
  final double bottomClearance;

  @override
  State<GrammarArticleChapterPage> createState() =>
      _GrammarArticleChapterPageState();
}

class _GrammarArticleChapterPageState extends State<GrammarArticleChapterPage> {
  final _scroll = ScrollController();
  final _stepKeys = <int, GlobalKey>{};

  /// Steps already on screen when the page opened appear without animation
  /// past the first; only steps revealed afterwards slide in.
  late int _shownAtOpen;

  GlobalKey _keyFor(int step) => _stepKeys.putIfAbsent(step, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _shownAtOpen = widget.revealedSteps;
  }

  @override
  void didUpdateWidget(covariant GrammarArticleChapterPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revealedSteps > oldWidget.revealedSteps) {
      final step = widget.revealedSteps - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(step));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Bring [step] into view: its end above the Continue button, but never
  /// scroll its start off the top.
  void _scrollTo(int step) {
    if (!mounted || !_scroll.hasClients) return;
    final object = _stepKeys[step]?.currentContext?.findRenderObject();
    if (object == null || !object.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (viewport == null) return;
    final position = _scroll.position;
    final toStart = viewport.getOffsetToReveal(object, 0).offset - 16;
    final toEnd =
        viewport.getOffsetToReveal(object, 1).offset + widget.bottomClearance;
    final target = (toEnd < toStart ? toEnd : toStart)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target <= position.pixels) return;
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final steps = widget.chapter.steps;
    final shown = widget.revealedSteps.clamp(0, steps.length);
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(16, 12, 16, widget.bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  l10n.grammarArticlePartOf(
                    widget.partNumber,
                    widget.partCount,
                  ),
                  key: const ValueKey<String>('grammar-article-part-label'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          if (widget.chapter.title.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              widget.chapter.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
          const SizedBox(height: 14),
          for (var i = 0; i < shown; i++)
            _StepReveal(
              key: _keyFor(i),
              animate: i == 0 || i >= _shownAtOpen,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: GrammarArticleMarkdownBody(data: steps[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _StepReveal extends StatelessWidget {
  const _StepReveal({super.key, required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
