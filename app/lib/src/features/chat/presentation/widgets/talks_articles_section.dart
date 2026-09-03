import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const double kTalksArticleCardHeight = 168;

class TalksArticlesSection extends StatelessWidget {
  const TalksArticlesSection({
    super.key,
    required this.articles,
    required this.loading,
    required this.onSelect,
    this.enabled = true,
    this.limit,
    this.padded = true,
    this.grid = false,
    this.showTitle = true,
    this.onSeeAll,
    this.onAiPick,
  });

  final List<GrammarCatalogFeature> articles;
  final bool loading;
  final ValueChanged<GrammarCatalogFeature> onSelect;
  final VoidCallback? onAiPick;
  final bool enabled;
  final int? limit;
  final bool padded;
  final bool grid;
  final bool showTitle;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final visible = limit == null ? articles : articles.take(limit!).toList();
    final showAiPick = onAiPick != null && articles.isNotEmpty;
    final showHeaderRow = showTitle || showAiPick || onSeeAll != null;
    return Padding(
      padding:
          padded ? const EdgeInsets.fromLTRB(16, 8, 16, 8) : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeaderRow) ...[
            Row(
              children: [
                if (showTitle)
                  Expanded(
                    child: Text(
                      l10n.talksArticlesYouRead,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  )
                else
                  const Spacer(),
                if (showAiPick)
                  TextButton(
                    onPressed: enabled ? onAiPick : null,
                    child: Text(l10n.talksLetAiPick),
                  ),
                if (onSeeAll != null)
                  TextButton(
                    onPressed: enabled ? onSeeAll : null,
                    child: Text(l10n.talksSeeAll),
                  ),
              ],
            ),
            const SizedBox(height: 4),
          ],
          if (loading)
            const _TalksArticlesLoadingRow()
          else if (articles.isEmpty)
            Text(
              l10n.talksArticlesEmpty,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            )
          else if (grid)
            LayoutBuilder(
              builder: (context, constraints) {
                final width = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final article in visible)
                      SizedBox(
                        width: width,
                        height: kTalksArticleCardHeight,
                        child: _TalksArticleCard(
                          article: article,
                          onTap: enabled ? () => onSelect(article) : null,
                        ),
                      ),
                  ],
                );
              },
            )
          else
            SizedBox(
              height: kTalksArticleCardHeight + kTalksCardShadowPad,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 2, bottom: 8),
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final article = visible[index];
                  return _TalksArticleCard(
                    article: article,
                    onTap: enabled ? () => onSelect(article) : null,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _TalksArticleCard extends StatelessWidget {
  const _TalksArticleCard({
    required this.article,
    required this.onTap,
  });

  final GrammarCatalogFeature article;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: LearnHubTileChrome.clip(
        border: LearnHubTileChrome.outline(
          Theme.of(context).colorScheme,
          enabled: onTap != null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  kTalksArticlesAsset,
                  fit: BoxFit.cover,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x55000000),
                        Color(0xCC1A1A1A),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        article.cefr,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.86),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        article.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      if (article.articleDescription.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          article.articleDescription.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.88),
                                  ),
                        ),
                      ],
                      const Spacer(),
                      Align(
                        alignment: Alignment.bottomRight,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chevron_right_rounded,
                            color: ChatStyle.greenDeep,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TalksArticlesLoadingRow extends StatelessWidget {
  const _TalksArticlesLoadingRow();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LearnPulsingPlaceholder(
      builder: (context, fill) {
        return SizedBox(
          height: kTalksArticleCardHeight + kTalksCardShadowPad,
          child: Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Row(
              children: [
                Expanded(child: _articleBone(scheme, fill)),
                const SizedBox(width: 12),
                Expanded(child: _articleBone(scheme, fill)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _articleBone(ColorScheme scheme, Color fill) {
    return pulsingHubCard(
      scheme: scheme,
      height: kTalksArticleCardHeight,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          learnPlaceholderBone(fill, width: 28, height: 10),
          const SizedBox(height: 8),
          learnPlaceholderBone(fill, width: double.infinity, height: 14),
          const SizedBox(height: 8),
          learnPlaceholderBone(fill, width: double.infinity, height: 10),
          const Spacer(),
          Align(
            alignment: Alignment.bottomRight,
            child:
                learnPlaceholderBone(fill, width: 28, height: 28, radius: 14),
          ),
        ],
      ),
    );
  }
}
