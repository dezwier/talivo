import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_show.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_tile_data.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_tile_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class LearnMicroArticlesSection extends StatefulWidget {
  const LearnMicroArticlesSection({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isOnline,
    this.isCurrentTab = true,
  });

  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isOnline;

  /// When false, catalog loading is deferred until the tab is first shown.
  final bool isCurrentTab;

  @override
  State<LearnMicroArticlesSection> createState() =>
      _LearnMicroArticlesSectionState();
}

class _LearnMicroArticlesSectionState extends State<LearnMicroArticlesSection> {
  bool _isLoading = false;
  String? _error;
  List<GrammarCatalogFeature> _features = const [];
  GrammarCatalogGroupBy _groupBy = GrammarCatalogGroupBy.category;
  String? _lastPairKey;

  @override
  void initState() {
    super.initState();
    if (widget.isCurrentTab) {
      _isLoading = true;
      _loadFeaturesIfNeeded();
    }
  }

  @override
  void didUpdateWidget(covariant LearnMicroArticlesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final languagesChanged =
        oldWidget.learningLanguageCode != widget.learningLanguageCode ||
            oldWidget.nativeLanguageCode != widget.nativeLanguageCode;
    if (languagesChanged) {
      _lastPairKey = null;
    }
    if (widget.isCurrentTab && (languagesChanged || !oldWidget.isCurrentTab)) {
      if (languagesChanged || _features.isEmpty) {
        _isLoading = true;
      }
      _loadFeaturesIfNeeded(force: languagesChanged);
    }
  }

  Future<void> _loadFeaturesIfNeeded({bool force = false}) async {
    if (!widget.isCurrentTab) return;
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null ||
        learningCode.isEmpty ||
        nativeCode == null ||
        nativeCode.isEmpty) {
      if (!mounted) return;
      setState(() {
        _features = const [];
        _error = null;
        _lastPairKey = null;
        _isLoading = false;
      });
      return;
    }
    final pairKey =
        '${learningCode.toLowerCase()}::${nativeCode.toLowerCase()}';
    if (!force && _lastPairKey == pairKey && _features.isNotEmpty) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _lastPairKey = pairKey;
    });
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: learningCode,
        nativeLanguageCode: nativeCode,
      );
      if (!mounted) return;
      setState(() {
        _features = features;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _features = const [];
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _patchFeatureFavorite(int grammarCatalogFeatureId, bool isFavorite) {
    setState(() {
      _features = _features.map((f) {
        if (f.id != grammarCatalogFeatureId || f.articleFavorite == isFavorite) {
          return f;
        }
        return GrammarCatalogFeature(
          id: f.id,
          name: f.name,
          articleTitle: f.articleTitle,
          articleDescription: f.articleDescription,
          cefr: f.cefr,
          lemmaCount: f.lemmaCount,
          step: f.step,
          articleRead: f.articleRead,
          articleFavorite: isFavorite,
        );
      }).toList();
    });
  }

  List<GrammarCatalogFeature> _featuresForTileKey(String tileKey) {
    final groups = buildGrammarCatalogFeatureGroups(_features, _groupBy);
    for (final group in groups) {
      if ('group:${group.key}' == tileKey) {
        return group.items;
      }
    }
    return const [];
  }

  Future<void> _openFeature(
    GrammarCatalogFeature feature, {
    VoidCallback? onAfterReadStateChange,
  }) async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final featureId = feature.id;
    await openGrammarArticleScreen(
      context: context,
      grammarCatalogId: featureId,
      nativeLanguageCode: nativeCode,
      learningLanguageCode: widget.learningLanguageCode,
      feature: feature,
      onFavoriteChanged: (favorite) {
        _patchFeatureFavorite(featureId, favorite);
        onAfterReadStateChange?.call();
      },
    );
  }

  Future<void> _showArticlesModal(LearnMicroArticlesTileData tile) async {
    if (tile.features.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var features = tile.features;
        return StatefulBuilder(
          builder: (context, setModalState) {
            final modalTile = LearnMicroArticlesTileData(
              key: tile.key,
              title: tile.title,
              subtitle: tile.subtitle,
              icon: tile.icon,
              iconBg: tile.iconBg,
              iconColor: tile.iconColor,
              showCategoryIconOnRows: tile.showCategoryIconOnRows,
              features: features,
            );
            return DraggableSheetWrapper(
              childBuilder: (scrollController) => LearnMicroArticlesTileDrawer(
                tile: modalTile,
                isOnline: widget.isOnline,
                scrollController: scrollController,
                lockUpcoming: true,
                progressFeatures: _features,
                onOpenFeature: (feature) async {
                  await _openFeature(
                    feature,
                    onAfterReadStateChange: () {
                      if (!sheetContext.mounted) return;
                      setModalState(() {
                        features = _featuresForTileKey(tile.key);
                      });
                    },
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_features.isEmpty) {
      if (!widget.isCurrentTab && !_isLoading && _lastPairKey == null) {
        return const SizedBox.expand();
      }
      return AppRefreshIndicator(
        onRefresh: () => _loadFeaturesIfNeeded(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          children: [
            if (_isLoading)
              const LearnMicroArticlesLoadingPlaceholder()
            else
              SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.35,
                child: Center(
                  child: Text(
                    _error != null
                        ? l10n.guideCatalogLoadError
                        : l10n.guideCatalogEmpty,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final groups = buildGrammarCatalogFeatureGroups(_features, _groupBy);

    final tiles = <LearnMicroArticlesTileData>[
      for (final group in groups)
        LearnMicroArticlesTileData(
          key: 'group:${group.key}',
          title: _groupBy == GrammarCatalogGroupBy.category
              ? group.key
              : '${group.key} Level CEFR',
          subtitle: _groupBy == GrammarCatalogGroupBy.category
              ? grammarCatalogCategoryShortExplanation(group.key)
              : grammarCatalogCefrShortExplanation(group.key),
          icon: _groupBy == GrammarCatalogGroupBy.category
              ? grammarCatalogCategoryIcon(group.key)
              : grammarCatalogCefrIcon(group.key),
          iconBg: _groupBy == GrammarCatalogGroupBy.category
              ? grammarCatalogCategoryPastelBg(group.key, colorScheme)
              : grammarCatalogCefrPastelBg(group.key, colorScheme),
          iconColor: _groupBy == GrammarCatalogGroupBy.category
              ? grammarCatalogOnPastelBg(
                  grammarCatalogCategoryPastelBg(group.key, colorScheme),
                  colorScheme,
                )
              : grammarCatalogOnPastelBg(
                  grammarCatalogCefrPastelBg(group.key, colorScheme),
                  colorScheme,
                ),
          showCategoryIconOnRows: _groupBy == GrammarCatalogGroupBy.cefr,
          features: group.items,
        ),
    ];

    return AppRefreshIndicator(
      onRefresh: () => _loadFeaturesIfNeeded(force: true),
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.guideCatalogLoadError,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _buildSectionTitle(
                  context,
                  icon: Icons.grid_view_outlined,
                  title: l10n.guideCatalogSectionTitle,
                ),
              ),
              Text(
                'Category',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: _groupBy == GrammarCatalogGroupBy.category
                      ? colorScheme.onSurface
                      : colorScheme.onSurface.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w600,
                ),
              ),
              Switch(
                value: _groupBy == GrammarCatalogGroupBy.cefr,
                activeThumbColor: colorScheme.onSurface,
                activeTrackColor:
                    colorScheme.outline.withValues(alpha: 0.35),
                inactiveThumbColor:
                    colorScheme.onSurface.withValues(alpha: 0.75),
                inactiveTrackColor:
                    colorScheme.outline.withValues(alpha: 0.2),
                trackOutlineColor: const WidgetStatePropertyAll<Color>(
                    Colors.transparent),
                onChanged: (isCefr) {
                  final next = isCefr
                      ? GrammarCatalogGroupBy.cefr
                      : GrammarCatalogGroupBy.category;
                  if (next == _groupBy) return;
                  setState(() {
                    _groupBy = next;
                  });
                },
              ),
              Text(
                'CEFR',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: _groupBy == GrammarCatalogGroupBy.cefr
                      ? colorScheme.onSurface
                      : colorScheme.onSurface.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < tiles.length; i += 2)
            _buildTileRow(
              context: context,
              left: tiles[i],
              right: i + 1 < tiles.length ? tiles[i + 1] : null,
            ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(
    BuildContext context, {
    required IconData icon,
    required String title,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          icon,
          size: 20,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildTileRow({
    required BuildContext context,
    required LearnMicroArticlesTileData left,
    LearnMicroArticlesTileData? right,
    VoidCallback? onTapLeft,
    VoidCallback? onTapRight,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _buildTileCard(context, left, onTap: onTapLeft),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : _buildTileCard(context, right, onTap: onTapRight),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTileCard(
    BuildContext context,
    LearnMicroArticlesTileData tile, {
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final showProgress = tile.showReadProgress;
    final totalCount = tile.progressTotalCount ?? tile.features.length;
    final readCount = tile.progressReadCount ??
        tile.features.where((f) => f.articleRead).length;
    final readProgress =
        totalCount <= 0 ? 0.0 : (readCount / totalCount).clamp(0.0, 1.0);
    final countLabel = totalCount <= 0 ? '0' : '$readCount/$totalCount';
    final handleTap = onTap ??
        () {
          unawaited(_showArticlesModal(tile));
        };
    final titleStyle = Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        );
    final caret = Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: colorScheme.onSurface.withValues(alpha: 0.6),
    );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: tile.iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.all(7),
                child: Icon(
                  tile.icon,
                  color: tile.iconColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  tile.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              ),
              if (tile.inlineCount != null)
                Text(
                  ' (${tile.inlineCount})',
                  style: titleStyle?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
            ],
          ),
          if (tile.subtitle.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              tile.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.68),
                  ),
            ),
          ],
          if (showProgress) const Spacer(),
          const SizedBox(height: 6),
          Row(
            children: [
              caret,
              if (showProgress) ...[
                const SizedBox(width: 4),
                Text(
                  countLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: handleTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showProgress) Expanded(child: content) else content,
                if (showProgress)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: readProgress,
                      backgroundColor:
                          colorScheme.outline.withValues(alpha: 0.16),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        tile.iconBg.withValues(alpha: 0.95),
                      ),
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
