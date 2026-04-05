import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Actions below the article: favorites toggle and optional next catalog item (API step order).
class GrammarArticleActionsBar extends StatefulWidget {
  const GrammarArticleActionsBar({
    super.key,
    required this.article,
    required this.feature,
    this.nextFeature,
    this.onGoToNextArticle,
    this.onFavoriteChanged,
    this.onReadChanged,
    this.onReadMutationApplied,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;
  final ValueChanged<bool>? onFavoriteChanged;
  final ValueChanged<bool>? onReadChanged;
  /// Called after [GrammarCatalogService.setArticleRead] completes (catalog can re-fetch flags).
  final VoidCallback? onReadMutationApplied;

  @override
  State<GrammarArticleActionsBar> createState() =>
      _GrammarArticleActionsBarState();
}

class _GrammarArticleActionsBarState extends State<GrammarArticleActionsBar> {
  late bool _favorite;
  late bool _read;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _favorite = widget.feature?.articleFavorite ?? false;
    _read = widget.article.articleRead;
  }

  @override
  void didUpdateWidget(covariant GrammarArticleActionsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.feature?.id != widget.feature?.id ||
        oldWidget.feature?.articleFavorite !=
            widget.feature?.articleFavorite) {
      setState(() {
        _favorite = widget.feature?.articleFavorite ?? false;
      });
    }
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.article.articleRead != widget.article.articleRead ||
        oldWidget.feature?.articleRead != widget.feature?.articleRead) {
      setState(() {
        _read = widget.article.articleRead;
      });
    }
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

  Future<void> _onToggleRead() async {
    if (_busy || widget.article.id <= 0) return;
    final next = !_read;
    setState(() {
      _busy = true;
      _read = next;
    });
    widget.onReadChanged?.call(next);
    await GrammarCatalogService.setArticleRead(
      grammarArticleId: widget.article.id,
      isRead: next,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onReadMutationApplied?.call();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final showFavorite = auth.isLoggedIn &&
        widget.article.id > 0 &&
        widget.feature != null;
    final showRead = auth.isLoggedIn && widget.article.id > 0;
    final showNext =
        widget.nextFeature != null && widget.onGoToNextArticle != null;

    if (!showFavorite && !showRead && !showNext) {
      return const SizedBox.shrink();
    }

    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final onSurface = theme.colorScheme.onSurface;

    final bar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showFavorite) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: actionShape,
              foregroundColor: onSurface,
            ),
            onPressed: _busy ? null : _onToggleFavorite,
            icon: Icon(
              _favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: _favorite ? const Color(0xFFFFC107) : null,
            ),
            label: Text(
              _favorite
                  ? l10n.grammarArticleButtonsRemoveFromFavorites
                  : l10n.grammarArticleButtonsAddToFavorites,
            ),
          ),
        ],
        if (showFavorite && showRead) const SizedBox(height: 10),
        if (showRead)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: actionShape,
              foregroundColor: onSurface,
            ),
            onPressed: _busy ? null : _onToggleRead,
            icon: Icon(
              _read
                  ? Icons.mark_email_unread_outlined
                  : Icons.check_circle_outline_rounded,
            ),
            label: Text(
              _read
                  ? l10n.grammarArticleButtonsMarkAsUnread
                  : l10n.grammarArticleButtonsMarkAsRead,
            ),
          ),
        if ((showFavorite || showRead) && showNext) const SizedBox(height: 10),
        if (showNext)
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              shape: actionShape,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              foregroundColor: onSurface,
            ),
            onPressed: widget.onGoToNextArticle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.grammarArticleButtonsNextArticle),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.grammarArticleButtonsNextArticleCaption(
                    widget.nextFeature!.articleTitle.isEmpty
                        ? widget.nextFeature!.name
                        : widget.nextFeature!.articleTitle,
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: bar,
    );
  }
}
