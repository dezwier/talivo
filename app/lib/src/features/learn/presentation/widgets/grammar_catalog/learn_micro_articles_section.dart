import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_show.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class LearnMicroArticlesSection extends StatefulWidget {
  const LearnMicroArticlesSection({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isOnline,
  });

  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isOnline;

  @override
  State<LearnMicroArticlesSection> createState() =>
      _LearnMicroArticlesSectionState();
}

class _LearnMicroArticlesSectionState extends State<LearnMicroArticlesSection> {
  bool _isLoading = false;
  String? _error;
  List<GrammarCatalogFeature> _features = const [];
  GrammarCatalogGroupBy _groupBy = GrammarCatalogGroupBy.category;
  bool _favoritesExpanded = false;
  String? _lastPairKey;

  @override
  void initState() {
    super.initState();
    _loadFeaturesIfNeeded();
  }

  @override
  void didUpdateWidget(covariant LearnMicroArticlesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.learningLanguageCode != widget.learningLanguageCode ||
        oldWidget.nativeLanguageCode != widget.nativeLanguageCode) {
      _loadFeaturesIfNeeded(force: true);
    }
  }

  Future<void> _loadFeaturesIfNeeded({bool force = false}) async {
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

  Future<void> _refreshReadFlagsOnly() async {
    if (!mounted) return;
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null ||
        learningCode.isEmpty ||
        nativeCode == null ||
        nativeCode.isEmpty ||
        _features.isEmpty) {
      return;
    }

    List<GrammarCatalogFeature> fresh;
    try {
      fresh = await GrammarCatalogService.getFeatures(
        learningLanguageCode: learningCode,
        nativeLanguageCode: nativeCode,
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;

    final byId = {for (final f in fresh) f.id: f};
    setState(() {
      _features = _features.map((f) {
        final u = byId[f.id];
        if (u == null) return f;
        if (f.articleRead == u.articleRead &&
            f.articleFavorite == u.articleFavorite) {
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
          articleRead: u.articleRead,
          articleFavorite: u.articleFavorite,
        );
      }).toList();
    });
  }

  void _patchFeatureRead(int grammarCatalogFeatureId, bool articleRead) {
    setState(() {
      _features = _features.map((f) {
        if (f.id != grammarCatalogFeatureId || f.articleRead == articleRead) {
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
          articleRead: articleRead,
          articleFavorite: f.articleFavorite,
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

  Future<void> _onArticleReadStateChanged([
    VoidCallback? onAfterRefresh,
  ]) async {
    await _refreshReadFlagsOnly();
    onAfterRefresh?.call();
  }

  Future<void> _openFeature(
    GrammarCatalogFeature feature, {
    VoidCallback? onAfterReadStateChange,
  }) async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final featureId = feature.id;
    await showGrammarArticleDrawer(
      context: context,
      grammarCatalogId: featureId,
      nativeLanguageCode: nativeCode,
      learningLanguageCode: widget.learningLanguageCode,
      feature: feature,
      onReadingStopped: () {
        unawaited(_onArticleReadStateChanged(onAfterReadStateChange));
      },
      onReadChanged: (read) {
        _patchFeatureRead(featureId, read);
        onAfterReadStateChange?.call();
      },
      onReadMutationApplied: () {
        unawaited(_onArticleReadStateChanged(onAfterReadStateChange));
      },
    );
  }

  Future<void> _showArticlesModal(_LearnMicroArticlesTileData tile) async {
    if (tile.features.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var features = tile.features;
        return StatefulBuilder(
          builder: (context, setModalState) {
            final modalTile = _LearnMicroArticlesTileData(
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
              childBuilder: (scrollController) => _LearnMicroArticlesTileDrawer(
                tile: modalTile,
                isOnline: widget.isOnline,
                scrollController: scrollController,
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
    if (_features.isEmpty && _isLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_features.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final groups = buildGrammarCatalogFeatureGroups(_features, _groupBy);
    final resumeFeature = grammarCatalogResumeLearningTrackFeature(_features);
    final favorites =
        favoriteGrammarCatalogFeaturesInGroupOrder(_features, _groupBy);

    final tiles = <_LearnMicroArticlesTileData>[
      for (final group in groups)
        _LearnMicroArticlesTileData(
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 20, 40, 30),
          child: Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outline.withValues(alpha: 0.22),
          ),
        ),
        Row(
          children: [
            Icon(
              Icons.menu_book_rounded,
              size: 20,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              l10n.lemmaActionGrammarLabel,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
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
              activeTrackColor: colorScheme.outline.withValues(alpha: 0.35),
              inactiveThumbColor: colorScheme.onSurface.withValues(alpha: 0.75),
              inactiveTrackColor: colorScheme.outline.withValues(alpha: 0.2),
              trackOutlineColor:
                  const WidgetStatePropertyAll<Color>(Colors.transparent),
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
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Failed to load language features catalog.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ),
        if (resumeFeature != null)
          _buildDirectArticleSection(
            context: context,
            title: l10n.grammarCatalogResumeLearningSectionTitle,
            titleIcon: Icons.play_circle_rounded,
            features: <GrammarCatalogFeature>[resumeFeature],
            showCategoryIcon: _groupBy == GrammarCatalogGroupBy.cefr,
            dimReadRows: true,
          ),
        if (favorites.isNotEmpty)
          _buildDirectArticleSection(
            context: context,
            title: l10n.grammarCatalogFavoritesSectionTitle,
            titleIcon: Icons.star_rounded,
            titleIconColor: const Color(0xFFFFCA28),
            features: favorites,
            showCategoryIcon: _groupBy == GrammarCatalogGroupBy.cefr,
            dimReadRows: false,
            isAccordion: true,
            isExpanded: _favoritesExpanded,
            showCountInHeader: true,
            onExpandedChanged: (next) {
              setState(() => _favoritesExpanded = next);
            },
          ),
        for (int i = 0; i < tiles.length; i += 2)
          _buildTileRow(
            context: context,
            left: tiles[i],
            right: i + 1 < tiles.length ? tiles[i + 1] : null,
          ),
      ],
    );
  }

  Widget _buildDirectArticleSection({
    required BuildContext context,
    required String title,
    required IconData titleIcon,
    Color? titleIconColor,
    required List<GrammarCatalogFeature> features,
    required bool showCategoryIcon,
    required bool dimReadRows,
    bool isAccordion = false,
    bool isExpanded = true,
    bool showCountInHeader = false,
    ValueChanged<bool>? onExpandedChanged,
  }) {
    if (features.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    Widget buildFeatureRow(GrammarCatalogFeature feature) {
      return IgnorePointer(
        ignoring: !widget.isOnline,
        child: Opacity(
          opacity: widget.isOnline ? 1 : 0.6,
          child: GrammarCatalogFeatureRow(
            onTap: () => _openFeature(feature),
            isSelected: false,
            categoryLabel: grammarCatalogCategoryFromFeatureName(feature.name),
            cefr: feature.cefr,
            showCategoryIcon: showCategoryIcon,
            step: feature.step,
            title: feature.articleTitle,
            description: feature.articleDescription,
            isRead: feature.articleRead,
            dimWhenRead: dimReadRows,
          ),
        ),
      );
    }

    final listContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < features.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: colorScheme.outline.withValues(alpha: 0.2),
            ),
          buildFeatureRow(features[i]),
        ],
      ],
    );

    final listBody = isAccordion
        ? ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOutCubic,
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: isExpanded ? 1 : 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeInOut,
                  opacity: isExpanded ? 1 : 0,
                  child: listContent,
                ),
              ),
            ),
          )
        : listContent;
    final tileSurfaceColor = colorScheme.surface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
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
          color: tileSurfaceColor,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: theme.copyWith(
              colorScheme: colorScheme.copyWith(surface: tileSurfaceColor),
            ),
            child: Container(
              foregroundDecoration: BoxDecoration(
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.2),
                  width: 1,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      10,
                      14,
                      isAccordion && !isExpanded ? 10 : 4,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: isAccordion
                          ? () => onExpandedChanged?.call(!isExpanded)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              titleIcon,
                              size: 18,
                              color: titleIconColor ??
                                  colorScheme.onSurface.withValues(alpha: 0.8),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (showCountInHeader) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${features.length}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color:
                                      colorScheme.onSurface.withValues(alpha: 0.5),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (isAccordion)
                              AnimatedRotation(
                                duration: const Duration(milliseconds: 180),
                                turns: isExpanded ? 0.25 : 0,
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  listBody,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTileRow({
    required BuildContext context,
    required _LearnMicroArticlesTileData left,
    _LearnMicroArticlesTileData? right,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildTileCard(context, left)),
          const SizedBox(width: 10),
          Expanded(
            child: right == null
                ? const SizedBox.shrink()
                : _buildTileCard(context, right),
          ),
        ],
      ),
    );
  }

  Widget _buildTileCard(
    BuildContext context,
    _LearnMicroArticlesTileData tile,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final readCount = tile.features.where((f) => f.articleRead).length;
    final countLabel =
        tile.features.isEmpty ? '0' : '$readCount/${tile.features.length}';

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
          onTap: () => _showArticlesModal(tile),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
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
                      child: Icon(tile.icon, color: tile.iconColor, size: 18),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  tile.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  tile.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.68),
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  countLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w600,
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

class _LearnMicroArticlesTileData {
  const _LearnMicroArticlesTileData({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.showCategoryIconOnRows,
    required this.features,
  });

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool showCategoryIconOnRows;
  final List<GrammarCatalogFeature> features;
}

class _LearnMicroArticlesTileDrawer extends StatelessWidget {
  const _LearnMicroArticlesTileDrawer({
    required this.tile,
    required this.isOnline,
    required this.scrollController,
    required this.onOpenFeature,
  });

  final _LearnMicroArticlesTileData tile;
  final bool isOnline;
  final ScrollController? scrollController;
  final Future<void> Function(GrammarCatalogFeature feature) onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tile.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tile.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: EdgeInsets.only(
                    top: 2,
                    bottom: MediaQuery.of(context).padding.bottom + 12,
                  ),
                  itemCount: tile.features.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colorScheme.outline.withValues(alpha: 0.2),
                  ),
                  itemBuilder: (ctx, i) {
                    final feature = tile.features[i];
                    return IgnorePointer(
                      ignoring: !isOnline,
                      child: Opacity(
                        opacity: isOnline ? 1 : 0.6,
                        child: GrammarCatalogFeatureRow(
                          onTap: () => onOpenFeature(feature),
                          isSelected: false,
                          categoryLabel: grammarCatalogCategoryFromFeatureName(
                            feature.name,
                          ),
                          cefr: feature.cefr,
                          showCategoryIcon: tile.showCategoryIconOnRows,
                          step: feature.step,
                          title: feature.articleTitle,
                          description: feature.articleDescription,
                          isRead: feature.articleRead,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
