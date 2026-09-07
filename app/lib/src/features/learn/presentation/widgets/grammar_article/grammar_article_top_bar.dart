import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_meta_chips.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const Color kGrammarArticleFavoriteGold = Color(0xFFFFC107);

/// Compact title row: category icon, title, optional favorite star, dismiss.
class GrammarArticleTopBar extends StatefulWidget {
  const GrammarArticleTopBar({
    super.key,
    required this.article,
    required this.feature,
    required this.onDismiss,
    this.onFavoriteChanged,
    this.showMetaChips = false,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final VoidCallback onDismiss;
  final ValueChanged<bool>? onFavoriteChanged;

  /// CEFR/category chips instead of the title (title stays in the body).
  final bool showMetaChips;

  @override
  State<GrammarArticleTopBar> createState() => _GrammarArticleTopBarState();
}

class _GrammarArticleTopBarState extends State<GrammarArticleTopBar> {
  late bool _favorite;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _favorite = widget.feature?.articleFavorite ?? false;
  }

  @override
  void didUpdateWidget(covariant GrammarArticleTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.feature?.id != widget.feature?.id ||
        oldWidget.feature?.articleFavorite != widget.feature?.articleFavorite) {
      _favorite = widget.feature?.articleFavorite ?? false;
    }
  }

  bool get _showFavorite {
    final auth = context.watch<AuthProvider>();
    return auth.isLoggedIn &&
        widget.article.hasBody &&
        widget.article.id > 0 &&
        widget.feature != null;
  }

  Future<void> _onToggleFavorite() async {
    if (_busy || widget.article.id <= 0 || widget.feature == null) return;
    final next = !_favorite;
    setState(() {
      _busy = true;
      _favorite = next;
    });
    await GrammarCatalogService.setArticleFavorite(
      grammarArticleId: widget.article.id,
      isFavorite: next,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onFavoriteChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final title = widget.article.headingTitle(widget.feature);
    final categoryLabel = widget.feature == null
        ? ''
        : grammarCatalogCategoryFromFeatureName(widget.feature!.name);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.showMetaChips)
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: GrammarArticleMetaChips(
                  theme: theme,
                  feature: widget.feature,
                  compact: true,
                ),
              ),
            )
          else ...[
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
          ],
          if (_showFavorite) ...[
            _FavoriteStarButton(
              isFavorite: _favorite,
              tooltip: _favorite
                  ? l10n.grammarArticleButtonsRemoveFromFavorites
                  : l10n.grammarArticleButtonsAddToFavorites,
              onPressed: _busy ? null : _onToggleFavorite,
            ),
            const SizedBox(width: 8),
          ],
          CircularHeaderActionButton(
            icon: Icons.close_rounded,
            onPressed: widget.onDismiss,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          ),
        ],
      ),
    );
  }
}

class _FavoriteStarButton extends StatelessWidget {
  const _FavoriteStarButton({
    required this.isFavorite,
    required this.tooltip,
    required this.onPressed,
  });

  final bool isFavorite;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const size = CircularHeaderActionButton.size;
    return Tooltip(
      message: tooltip,
      child: IconButton(
        key: const ValueKey<String>('grammar-article-favorite'),
        onPressed: onPressed,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: size, height: size),
        visualDensity: VisualDensity.compact,
        icon: Icon(
          isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
          size: CircularHeaderActionButton.iconSize + 2,
          color: kGrammarArticleFavoriteGold,
        ),
      ),
    );
  }
}
