import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';

enum GrammarCatalogGroupBy {
  category,
  cefr,
}

class GrammarCatalogTab extends StatefulWidget {
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isCurrentTab;
  final int tutorialRunId;

  const GrammarCatalogTab({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isCurrentTab,
    required this.tutorialRunId,
  });

  @override
  State<GrammarCatalogTab> createState() => _GrammarCatalogTabState();
}

class _GrammarCatalogTabState extends State<GrammarCatalogTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // Cache across widget rebuilds so we don't re-fetch every time the user
  // revisits Learn -> Grammar.
  static final Map<String, List<GrammarCatalogFeature>>
      _featuresCacheByLearningAndNativeLang = <String, List<GrammarCatalogFeature>>{};
  static final Map<String, GrammarArticle>
      _articleCacheByNativeAndFeatureId = <String, GrammarArticle>{};

  bool _hasLoadedOnce = false;
  bool _isLoadingFeatures = false;
  String? _featuresError;
  List<GrammarCatalogFeature> _features = const [];

  final Map<int, GrammarArticle> _articleCache = {};
  final Map<int, GrammarTaggedLemmasResponse> _taggedLemmasCache = {};
  GrammarCatalogFeature? _selectedFeature;
  GrammarArticle? _selectedArticle;
  bool _isLoadingArticle = false;
  bool _isLoadingTaggedLemmas = false;
  GrammarTaggedLemmasResponse? _selectedTaggedLemmas;

  GrammarCatalogGroupBy _groupBy = GrammarCatalogGroupBy.cefr;

  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _tutorialOverlayEntry?.remove();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant GrammarCatalogTab oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.learningLanguageCode != oldWidget.learningLanguageCode ||
        widget.nativeLanguageCode != oldWidget.nativeLanguageCode) {
      // Reset selection + cached data when languages change.
      _hasLoadedOnce = false;
      _features = const [];
      _featuresError = null;
      _articleCache.clear();
      _selectedFeature = null;
      _selectedArticle = null;
      _isLoadingArticle = false;
    }

    if (widget.tutorialRunId != oldWidget.tutorialRunId) {
      _startGrammarTutorial();
    }

    if (widget.isCurrentTab) {
      _maybeLoadFeatures();
    }
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startGrammarTutorial() {
    _tutorialStep = 0;
    _removeTutorialOverlay();
    if (!context.mounted) return;

    final config = TutorialStepConfig(
      messages: const [
        'Explore the grammar catalog, switch grouping (Category/CEFR), and tap a feature to read its article.'
      ],
      keys: const [],
    );

    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        setState(() {
          _tutorialStep = newStep;
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  Future<void> _maybeLoadFeatures() async {
    if (_hasLoadedOnce || _isLoadingFeatures || _features.isNotEmpty) return;
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null ||
        learningCode.isEmpty ||
        nativeCode == null ||
        nativeCode.isEmpty) {
      return;
    }

    _isLoadingFeatures = true;
    _featuresError = null;
    _features = const [];

    final normalizedLearningCode = learningCode.toLowerCase();
    final normalizedNativeCode = nativeCode.toLowerCase();
    final cacheKey = '$normalizedLearningCode@$normalizedNativeCode';
    final cached = _featuresCacheByLearningAndNativeLang[cacheKey];
    if (cached != null) {
      if (!mounted) return;
      setState(() {
        _features = cached;
        _featuresError = null;
        _hasLoadedOnce = true;
        _isLoadingFeatures = false;
      });
      return;
    }
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: learningCode,
        nativeLanguageCode: nativeCode,
      );
      if (!mounted) return;
      setState(() {
        _features = features;
        _featuresError = null;
        _hasLoadedOnce = true;
      });

      _featuresCacheByLearningAndNativeLang[cacheKey] = features;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _featuresError = e.toString();
        _hasLoadedOnce = true;
      });
    } finally {
      _isLoadingFeatures = false;
    }
  }

  String _categoryFromFeatureName(String featureName) {
    final parts = featureName.split('.');
    final category = parts.isNotEmpty ? parts.first : featureName;
    final raw = category.replaceAll('_', ' ');
    return _toTitleCase(raw);
  }

  String _toTitleCase(String input) {
    final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return normalized;
    return normalized
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          if (word.length <= 2) return word.toUpperCase();
          final lower = word.toLowerCase();
          return '${lower[0].toUpperCase()}${lower.substring(1)}';
        })
        .join(' ');
  }

  int _stableHash(String value) {
    var hash = 0;
    for (final codeUnit in value.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    return hash;
  }

  IconData _categoryIcon(String categoryLabel) {
    // Categories are derived from YAML feature name prefixes, so we may not
    // have a finite lookup table. Use a deterministic icon mapping.
    if (categoryLabel.trim().isEmpty) return Icons.book_rounded;

    // Explicit overrides for the top-level grammar domains so they don't
    // accidentally collide with the hash-based fallback.
    final normalized =
        categoryLabel.trim().toLowerCase().replaceAll('_', ' ');
    switch (normalized) {
      case 'phonology':
        // Sound-related.
        return Icons.hearing_rounded;
      case 'lexicon semantics':
      case 'lexonsementix':
        // Dictionary/vocabulary-related.
        return Icons.library_books_rounded;
      case 'pragmatics':
        // Communication / discourse-related.
        return Icons.chat_bubble_rounded;
      default:
        break;
    }

    const icons = <IconData>[
      Icons.translate_rounded,
      Icons.rule_rounded,
      Icons.format_list_bulleted_rounded,
      Icons.g_translate_rounded,
      Icons.spellcheck_rounded,
      Icons.subtitles_rounded,
      Icons.filter_alt_rounded,
      Icons.format_quote_rounded,
      Icons.auto_awesome_rounded,
      Icons.change_history_rounded,
      Icons.tonality_rounded,
      Icons.grid_view_rounded,
    ];
    final idx = _stableHash(normalized) % icons.length;
    return icons[idx];
  }

  Color _cefrPastelBg(String cefr, ColorScheme colorScheme) {
    final normalized = cefr.trim().toUpperCase();
    // Pastel palette tuned for chips/backgrounds.
    switch (normalized) {
      case 'A1':
        return Colors.blue.shade100;
      case 'A2':
        return Colors.green.shade100;
      case 'B1':
        return Colors.amber.shade100;
      case 'B2':
        return Colors.orange.shade100;
      case 'C1':
        return Colors.purple.shade100;
      case 'C2':
        return Colors.cyan.shade100;
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _onPastelBg(Color bg, ColorScheme colorScheme) {
    // Chips backgrounds above are light; default to onSurface.
    // Fallback to a luminance-based check for safety.
    return bg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;
  }

  List<_FeatureGroup> _buildGroups(List<GrammarCatalogFeature> features) {
    final Map<String, List<GrammarCatalogFeature>> map = {};
    final List<String> groupOrder = [];

    for (final f in features) {
      final key = _groupBy == GrammarCatalogGroupBy.category
          ? _categoryFromFeatureName(f.name)
          : f.cefr;
      map.putIfAbsent(key, () => <GrammarCatalogFeature>[]);
      map[key]!.add(f);
      if (!groupOrder.contains(key)) {
        groupOrder.add(key);
      }
    }

    return [
      for (final key in groupOrder)
        _FeatureGroup(key: key, items: map[key] ?? const [])
    ];
  }

  Future<void> _openArticleForFeature(
    GrammarCatalogFeature feature, {
    required bool isWideLayout,
  }) async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty) return;

    setState(() {
      _selectedFeature = feature;
      _selectedArticle = _articleCache[feature.id];
      _isLoadingArticle = _selectedArticle == null;
      _selectedTaggedLemmas = _taggedLemmasCache[feature.id];
      _isLoadingTaggedLemmas = _selectedTaggedLemmas == null;
    });

    try {
      if (_taggedLemmasCache.containsKey(feature.id)) {
        if (mounted) {
          setState(() => _isLoadingTaggedLemmas = false);
        }
      } else {
        try {
          final tagged = await GrammarCatalogService.getTaggedLemmas(
            grammarCatalogId: feature.id,
          );
          _taggedLemmasCache[feature.id] = tagged;
          if (mounted) {
            setState(() {
              _selectedTaggedLemmas = tagged;
              _isLoadingTaggedLemmas = false;
            });
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              _selectedTaggedLemmas = null;
              _isLoadingTaggedLemmas = false;
            });
          }
        }
      }

      if (_articleCache.containsKey(feature.id)) {
        if (!mounted) return;
        setState(() => _isLoadingArticle = false);
      } else {
        final normalizedNativeCode = nativeCode.toLowerCase();
        final articleCacheKey = '${feature.id}@$normalizedNativeCode';

        final cached = _articleCacheByNativeAndFeatureId[articleCacheKey];
        if (cached != null) {
          _articleCache[feature.id] = cached;
          if (!mounted) return;
          setState(() {
            _selectedArticle = cached;
            _isLoadingArticle = false;
          });
          if (!mounted) return;
          if (!isWideLayout) {
            _showArticleBottomSheet(cached);
          }
          return;
        }

        final article = await GrammarCatalogService.getArticle(
          grammarCatalogId: feature.id,
          nativeLanguageCode: nativeCode,
        );
        _articleCache[feature.id] = article;
        if (!mounted) return;

        // Store shared cache so we don't re-fetch next time.
        _articleCacheByNativeAndFeatureId[articleCacheKey] = article;
        setState(() {
          _selectedArticle = article;
          _isLoadingArticle = false;
        });
      }

      if (!mounted) return;
      if (!isWideLayout) {
        final article = _selectedArticle;
        if (article == null) return;
        _showArticleBottomSheet(article);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingArticle = false;
        _selectedArticle = null;
      });
    }
  }

  void _showArticleBottomSheet(GrammarArticle article) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (ctx) {
        return DraggableSheetWrapper(
          childBuilder: (scrollController) => _GrammarArticleView(
            article: article,
            feature: _selectedFeature,
            taggedLemmas: _selectedTaggedLemmas?.lemmas ?? const [],
            isLoadingTaggedLemmas: _isLoadingTaggedLemmas,
            learningLanguageCode: widget.learningLanguageCode,
            nativeLanguageCode: widget.nativeLanguageCode,
            scrollController: scrollController,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final hasLanguages = widget.learningLanguageCode != null &&
        widget.learningLanguageCode!.isNotEmpty &&
        widget.nativeLanguageCode != null &&
        widget.nativeLanguageCode!.isNotEmpty;

    if (!hasLanguages) {
      return const Center(child: CircularProgressIndicator());
    }

    // Only fetch when the tab is actually visible.
    if (widget.isCurrentTab) {
      _maybeLoadFeatures();
    }

    final width = MediaQuery.sizeOf(context).width;
    final isWideLayout = width >= AppTypography.wideScreenBreakpoint;

    final groups = _buildGroups(_features);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final featureListPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _featuresError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Failed to load grammar catalog.\n$_featuresError',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _isLoadingFeatures && _features.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : groups.isEmpty
                      ? const Center(child: Text('No grammar features found.'))
                      : ListView.builder(
                          padding:
                              const EdgeInsets.fromLTRB(12, 12, 12, 78),
                          itemCount: groups.length,
                          itemBuilder: (ctx, groupIndex) {
                            final g = groups[groupIndex];
                            final groupIsCategory = _groupBy == GrammarCatalogGroupBy.category;

                            final groupHeaderIconCategory = groupIsCategory
                                ? g.key
                                : (g.items.isNotEmpty
                                    ? _categoryFromFeatureName(g.items.first.name)
                                    : g.key);

                            final groupHeaderBg = groupIsCategory
                                ? colorScheme.primaryContainer.withValues(alpha: 0.08)
                                : _cefrPastelBg(g.key, colorScheme);

                            final groupHeaderOnBg = _onPastelBg(groupHeaderBg, colorScheme);

                            final groupHeaderLabel = groupIsCategory
                                ? g.key
                                : 'CEFR ${g.key}';

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: colorScheme.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colorScheme.outline
                                        .withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.05),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                  child: Theme(
                                  data: theme.copyWith(
                                    dividerColor: Colors.transparent,
                                    unselectedWidgetColor: theme
                                        .colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                                  child: ExpansionTile(
                                    initiallyExpanded: false,
                                    dense: true,
                                    minTileHeight: 0,
                                    tilePadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    childrenPadding: EdgeInsets.zero,
                                    title: Row(
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            color: groupHeaderBg,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          padding: const EdgeInsets.all(8),
                                          child: Icon(
                                            _categoryIcon(groupHeaderIconCategory),
                                            size: 20,
                                            color: groupHeaderOnBg,
                                    ),
                                        ),
                                        const SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            groupHeaderLabel,
                                            style: theme
                                                .textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${g.items.length}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            fontSize: 12,
                                            color: theme.colorScheme.onSurface
                                                .withValues(alpha: 0.55),
                                          ),
                                        ),
                                      ],
                                    ),
                                    trailing: Icon(
                                      Icons.chevron_right_rounded,
                                      size: 20,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                    children: [
                                      for (int i = 0; i < g.items.length; i++)
                                        ...[
                                          if (i > 0)
                                            Divider(
                                              height: 1,
                                              thickness: 1,
                                              indent: 16,
                                              endIndent: 16,
                                            ),
                                          _FeatureRow(
                                            onTap: () =>
                                                _openArticleForFeature(
                                                  g.items[i],
                                                  isWideLayout: isWideLayout,
                                                ),
                                            isSelected:
                                                _selectedFeature?.id ==
                                                    g.items[i].id,
                                            categoryLabel:
                                                _categoryFromFeatureName(
                                              g.items[i].name,
                                            ),
                                            cefr: g.items[i].cefr,
                                            showCategoryIcon:
                                                _groupBy ==
                                                    GrammarCatalogGroupBy.cefr,
                                            title: g.items[i].articleTitle,
                                            description:
                                                g.items[i].articleDescription,
                                          ),
                                        ],
                                    ],
                                  ),
                                  ),
                              ),
                            );
                          },
                        ),
        ),
      ],
    );

    Widget buildToggleFab() {
      final isCefr = _groupBy == GrammarCatalogGroupBy.cefr;
      final icon = isCefr ? Icons.school_rounded : Icons.category_rounded;
      final tooltip = isCefr ? 'Group by CEFR' : 'Group by Category';
      return FloatingActionButton.small(
        heroTag: 'grammar_catalog_group_by_fab',
        backgroundColor: colorScheme.surfaceContainerHighest,
        foregroundColor: colorScheme.onSurface,
        onPressed: () {
          setState(() {
            _groupBy = isCefr
                ? GrammarCatalogGroupBy.category
                : GrammarCatalogGroupBy.cefr;
          });
        },
        tooltip: tooltip,
        child: Icon(icon),
      );
    }

    final fabPositioned = Positioned(
      right: 12,
      bottom: MediaQuery.of(context).padding.bottom + 12,
      child: buildToggleFab(),
    );

    if (!isWideLayout) {
      return Stack(
        children: [
          // Keep the subtree alive across tab switches so returning to Grammar
          // is instant within the session.
          Offstage(
            offstage: !widget.isCurrentTab,
            child: IgnorePointer(
              ignoring: !widget.isCurrentTab,
              child: featureListPanel,
            ),
          ),
          fabPositioned,
        ],
      );
    }

    Widget articlePanel = Card(
      margin: const EdgeInsets.fromLTRB(0, 12, 12, 24),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      color: colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Builder(
          builder: (context) {
            if (_isLoadingArticle && _selectedArticle == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final article = _selectedArticle;
            if (article == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Article',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap a feature on the left to read the corresponding article in your native language.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                ],
              );
            }

            final feature = _selectedFeature;
            final categoryLabel = feature != null
                ? _categoryFromFeatureName(feature.name)
                : null;

            final cefrBg = feature != null
                ? _cefrPastelBg(feature.cefr, colorScheme)
                : colorScheme.surfaceContainerHighest;
            final cefrOnBg = feature != null
                ? _onPastelBg(cefrBg, colorScheme)
                : colorScheme.onSurface;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (categoryLabel != null) ...[
                              Chip(
                                avatar: Icon(
                                  _categoryIcon(categoryLabel),
                                  size: 18,
                                ),
                                label: Text(categoryLabel),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Chip(
                              label: Text(feature?.cefr ?? ''),
                              backgroundColor: cefrBg,
                              labelStyle: theme.textTheme.labelSmall?.copyWith(
                                color: cefrOnBg,
                                fontWeight: FontWeight.w800,
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _GrammarLemmaCarousel(
                          lemmas: _selectedTaggedLemmas?.lemmas ?? const [],
                          isLoading: _isLoadingTaggedLemmas,
                          learningLanguageCode: widget.learningLanguageCode,
                          nativeLanguageCode: widget.nativeLanguageCode,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          article.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          article.description,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        MarkdownBody(
                          data: article.text,
                          selectable: true,
                          styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                            p: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.7,
                            ),
                            a: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Offstage(
                  offstage: !widget.isCurrentTab,
                  child: IgnorePointer(
                    ignoring: !widget.isCurrentTab,
                    child: featureListPanel,
                  ),
                ),
              ),
              SizedBox(width: 16),
              SizedBox(width: 520, child: articlePanel),
            ],
          ),
        ),
        fabPositioned,
      ],
    );
  }
}

class _FeatureGroup {
  final String key;
  final List<GrammarCatalogFeature> items;

  const _FeatureGroup({
    required this.key,
    required this.items,
  });
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.onTap,
    required this.isSelected,
    required this.categoryLabel,
    required this.cefr,
    required this.showCategoryIcon,
    required this.title,
    required this.description,
  });

  final VoidCallback onTap;
  final bool isSelected;
  final String categoryLabel;
  final String cefr;
  /// When true (CEFR grouping): show a category icon-only badge.
  /// When false (Category grouping): show the CEFR colored badge.
  final bool showCategoryIcon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final icon = _parentCategoryIcon(context, categoryLabel);

    final cefrBg = _cefrPastelBgLocal(colorScheme, cefr);
    final cefrOnBg =
        cefrBg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;

    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.14)
          : colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showCategoryIcon)
                    Icon(
                      icon,
                      size: 20,
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cefrBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        cefr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cefrOnBg,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (description.trim().isNotEmpty)
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Helper: deterministic icon mapping derived from YAML category prefixes.
  IconData _parentCategoryIcon(BuildContext context, String category) {
    if (category.trim().isEmpty) return Icons.book_rounded;
    final normalized = category.trim().toLowerCase().replaceAll('_', ' ');

    // Explicit overrides for the top-level grammar domains.
    switch (normalized) {
      case 'phonology':
        return Icons.hearing_rounded;
      case 'lexicon semantics':
      case 'lexonsementix':
        return Icons.library_books_rounded;
      case 'pragmatics':
        return Icons.chat_bubble_rounded;
      default:
        break;
    }

    const icons = <IconData>[
      Icons.translate_rounded,
      Icons.rule_rounded,
      Icons.format_list_bulleted_rounded,
      Icons.g_translate_rounded,
      Icons.spellcheck_rounded,
      Icons.subtitles_rounded,
      Icons.filter_alt_rounded,
      Icons.format_quote_rounded,
      Icons.auto_awesome_rounded,
      Icons.change_history_rounded,
      Icons.tonality_rounded,
      Icons.grid_view_rounded,
    ];

    var hash = 0;
    for (final codeUnit in normalized.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    final idx = hash % icons.length;
    return icons[idx];
  }

  Color _cefrPastelBgLocal(ColorScheme colorScheme, String cefr) {
    final normalized = cefr.trim().toUpperCase();
    switch (normalized) {
      case 'A1':
        return Colors.blue.shade100;
      case 'A2':
        return Colors.green.shade100;
      case 'B1':
        return Colors.amber.shade100;
      case 'B2':
        return Colors.orange.shade100;
      case 'C1':
        return Colors.purple.shade100;
      case 'C2':
        return Colors.cyan.shade100;
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }
}

class _GrammarArticleView extends StatelessWidget {
  const _GrammarArticleView({
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.scrollController,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    String? categoryLabel;
    if (feature != null) {
      final parts = feature!.name.split('.');
      categoryLabel = parts.isNotEmpty
          ? _toTitleCase(parts.first.replaceAll('_', ' '))
          : null;
    }

    final cefrBg = feature != null
        ? _cefrPastelBgLocal(theme.colorScheme, feature!.cefr)
        : theme.colorScheme.surfaceContainerHighest;
    final cefrOnBg = cefrBg.computeLuminance() < 0.4
        ? Colors.white
        : theme.colorScheme.onSurface;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;

        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle (match ConceptDrawer)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (categoryLabel != null) ...[
                      Chip(
                        avatar: Icon(_categoryIconLocal(categoryLabel)),
                        label: Text(categoryLabel),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (feature != null)
                      Chip(
                        backgroundColor: cefrBg,
                        label: Text(
                          feature!.cefr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cefrOnBg,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _GrammarLemmaCarousel(
                  lemmas: taggedLemmas,
                  isLoading: isLoadingTaggedLemmas,
                  learningLanguageCode: learningLanguageCode,
                  nativeLanguageCode: nativeLanguageCode,
                ),
                const SizedBox(height: 22),
                Text(
                  article.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  article.description,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                MarkdownBody(
                  data: article.text,
                  selectable: true,
                  styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                    p: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.7,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _categoryIconLocal(String categoryLabel) {
    if (categoryLabel.trim().isEmpty) return Icons.book_rounded;

    final normalized =
        categoryLabel.trim().toLowerCase().replaceAll('_', ' ');

    // Explicit overrides for the top-level grammar domains so they don't
    // accidentally collide with the hash-based fallback.
    switch (normalized) {
      case 'phonology':
        return Icons.hearing_rounded;
      case 'lexicon semantics':
      case 'lexonsementix':
        return Icons.library_books_rounded;
      case 'pragmatics':
        return Icons.chat_bubble_rounded;
      default:
        break;
    }

    const icons = <IconData>[
      Icons.translate_rounded,
      Icons.rule_rounded,
      Icons.format_list_bulleted_rounded,
      Icons.g_translate_rounded,
      Icons.spellcheck_rounded,
      Icons.subtitles_rounded,
      Icons.filter_alt_rounded,
      Icons.format_quote_rounded,
      Icons.auto_awesome_rounded,
      Icons.change_history_rounded,
      Icons.tonality_rounded,
      Icons.grid_view_rounded,
    ];

    var hash = 0;
    for (final codeUnit in normalized.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    final idx = hash % icons.length;
    return icons[idx];
  }

  Color _cefrPastelBgLocal(ColorScheme colorScheme, String cefr) {
    final normalized = cefr.trim().toUpperCase();
    switch (normalized) {
      case 'A1':
        return Colors.blue.shade100;
      case 'A2':
        return Colors.green.shade100;
      case 'B1':
        return Colors.amber.shade100;
      case 'B2':
        return Colors.orange.shade100;
      case 'C1':
        return Colors.purple.shade100;
      case 'C2':
        return Colors.cyan.shade100;
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  String _toTitleCase(String input) {
    final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return normalized;
    return normalized
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          if (word.length <= 2) return word.toUpperCase();
          final lower = word.toLowerCase();
          return '${lower[0].toUpperCase()}${lower.substring(1)}';
        })
        .join(' ');
  }
}

class _GrammarLemmaCarousel extends StatelessWidget {
  const _GrammarLemmaCarousel({
    required this.lemmas,
    required this.isLoading,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
  });

  final List<GrammarTaggedLemma> lemmas;
  final bool isLoading;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const SizedBox(
        height: 202,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (lemmas.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final captionStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
      height: 1.2,
      fontWeight: FontWeight.w600,
    );

    return SizedBox(
      height: 202,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: lemmas.length,
        itemBuilder: (ctx, i) {
          final lemma = lemmas[i];
          final term = HtmlEntityDecoder.decode(lemma.term);
          return Padding(
            padding: EdgeInsets.only(right: i == lemmas.length - 1 ? 0 : 10),
            child: _GrammarLemmaCard(
              conceptId: lemma.conceptId,
              term: term,
              captionStyle: captionStyle,
              onTap: () {
                final learning = learningLanguageCode?.trim();
                final native = nativeLanguageCode?.trim();
                showConceptDrawer(
                  context,
                  conceptId: lemma.conceptId,
                  languageVisibility: {
                    if (native != null && native.isNotEmpty) native: true,
                    if (learning != null && learning.isNotEmpty) learning: true,
                  },
                  languagesToShow: [
                    if (native != null && native.isNotEmpty) native,
                    if (learning != null && learning.isNotEmpty) learning,
                  ],
                  targetLanguageCode: learning,
                  sourceLanguageCode: native,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _GrammarLemmaCard extends StatelessWidget {
  const _GrammarLemmaCard({
    required this.conceptId,
    required this.term,
    required this.captionStyle,
    required this.onTap,
  });

  final int conceptId;
  final String term;
  final TextStyle? captionStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final item = PairedDictionaryItem(
      conceptId: conceptId,
      imageUrl: '/assets/$conceptId.jpg',
      cards: const [],
      topics: const [],
    );

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 144,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.0,
                child: ConceptImageWidget(
                  item: item,
                  showEditButtons: false,
                  onEditButtonsChanged: () {},
                ),
              ),
              const SizedBox(height: 10),
              Text(
                term,
                style: captionStyle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

