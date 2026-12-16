import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_chapters.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_heading.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_top_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_lemma_carousel.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// First page of a paged lesson: a hero card with the title, the lesson's
/// words, its opening paragraph and a map of the parts and checks ahead.
class GrammarArticleIntroPage extends StatelessWidget {
  const GrammarArticleIntroPage({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.preamble,
    required this.pages,
    required this.bottomClearance,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final String preamble;
  final List<GrammarArticleFlowPage> pages;
  final double bottomClearance;

  @override
  Widget build(BuildContext context) {
    final roadmap = _roadmap(pages);
    final quizCount =
        pages.where((p) => p.kind == GrammarArticleFlowKind.quiz).length;
    final minutes = estimateGrammarArticleMinutes(
      article.text,
      questionCount: quizCount,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroCard(article: article, feature: feature),
          if (taggedLemmas.isNotEmpty) const SizedBox(height: 18),
          GrammarLemmaCarousel(
            lemmas: taggedLemmas,
            isLoading: false,
            learningLanguageCode: learningLanguageCode,
            nativeLanguageCode: nativeLanguageCode,
          ),
          if (preamble.isNotEmpty) ...[
            const SizedBox(height: 18),
            GrammarArticleMarkdownBody(data: preamble, lead: true),
          ],
          if (article.hasBody && roadmap.isNotEmpty) ...[
            const SizedBox(height: 22),
            _RoadmapCard(entries: roadmap, minutes: minutes),
          ],
        ],
      ),
    );
  }
}

class _RoadmapEntry {
  const _RoadmapEntry.chapter(this.title)
      : quizCount = 0,
        isQuiz = false;

  const _RoadmapEntry.quiz(this.quizCount)
      : title = '',
        isQuiz = true;

  final String title;
  final int quizCount;
  final bool isQuiz;
}

/// Chapters in order, with each run of quiz pages as one check.
List<_RoadmapEntry> _roadmap(List<GrammarArticleFlowPage> pages) {
  final entries = <_RoadmapEntry>[];
  var quizRun = 0;
  void closeRun() {
    if (quizRun > 0) entries.add(_RoadmapEntry.quiz(quizRun));
    quizRun = 0;
  }

  for (final page in pages) {
    switch (page.kind) {
      case GrammarArticleFlowKind.intro:
        break;
      case GrammarArticleFlowKind.chapter:
        closeRun();
        entries.add(_RoadmapEntry.chapter(
          splitGrammarArticleChapterSteps(page.markdown ?? '').title,
        ));
      case GrammarArticleFlowKind.quiz:
        quizRun++;
    }
  }
  closeRun();
  return entries;
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.article, required this.feature});

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cefr = feature?.cefr ?? '';
    final tint = cefr.isEmpty
        ? scheme.primaryContainer
        : grammarCatalogCefrPastelBg(cefr, scheme);
    final categoryLabel = feature == null
        ? ''
        : grammarCatalogCategoryFromFeatureName(feature!.name);
    return DecoratedBox(
      key: const ValueKey<String>('grammar-article-intro-hero'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(tint.withValues(alpha: 0.62), scheme.surface),
            Color.alphaBlend(tint.withValues(alpha: 0.22), scheme.surface),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.85),
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  grammarCatalogCategoryIcon(categoryLabel),
                  color: scheme.primary,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(height: 14),
            GrammarArticleHeading(
              title: article.headingTitle(feature),
              description: article.description,
              hasBody: article.hasBody,
              largeTitle: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _RoadmapCard extends StatelessWidget {
  const _RoadmapCard({required this.entries, required this.minutes});

  final List<_RoadmapEntry> entries;
  final int minutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    var chapterNumber = 0;
    final chapterCount = entries.where((e) => !e.isQuiz).length;
    return DecoratedBox(
      key: const ValueKey<String>('grammar-article-intro-roadmap'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.grammarArticleInThisLesson,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.grammarArticleReadingMinutes(minutes),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < entries.length; i++)
              _RoadmapRow(
                entry: entries[i],
                number: entries[i].isQuiz ? 0 : ++chapterNumber,
                chapterCount: chapterCount,
                isFirst: i == 0,
                isLast: i == entries.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _RoadmapRow extends StatelessWidget {
  const _RoadmapRow({
    required this.entry,
    required this.number,
    required this.chapterCount,
    required this.isFirst,
    required this.isLast,
  });

  final _RoadmapEntry entry;
  final int number;
  final int chapterCount;
  final bool isFirst;
  final bool isLast;

  static const double _dot = 28;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final line = scheme.outlineVariant;
    final label = entry.isQuiz
        ? '${l10n.grammarArticleQuickCheck} · '
            '${l10n.grammarArticleQuestionCount(entry.quizCount)}'
        : entry.title.isNotEmpty
            ? entry.title
            : l10n.grammarArticlePartOf(number, chapterCount);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _dot,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: isFirst ? Colors.transparent : line,
                  ),
                ),
                _dotFor(theme),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast ? Colors.transparent : line,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  label,
                  style: entry.isQuiz
                      ? theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        )
                      : theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dotFor(ThemeData theme) {
    final scheme = theme.colorScheme;
    if (entry.isQuiz) {
      return Container(
        width: _dot,
        height: _dot,
        decoration: const BoxDecoration(
          color: kGrammarArticleFavoriteGold,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.bolt_rounded,
          size: 18,
          color: Color(0xFF3E2723),
        ),
      );
    }
    return Container(
      width: _dot,
      height: _dot,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: theme.textTheme.labelLarge?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
