import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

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

  bool _hasLoadedOnce = false;
  bool _isLoadingFeatures = false;
  String? _featuresError;
  List<GrammarCatalogFeature> _features = const [];

  final Map<int, GrammarArticle> _articleCache = {};
  GrammarCatalogFeature? _selectedFeature;
  GrammarArticle? _selectedArticle;
  bool _isLoadingArticle = false;

  GrammarCatalogGroupBy _groupBy = GrammarCatalogGroupBy.category;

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
    final code = widget.learningLanguageCode?.trim();
    if (code == null || code.isEmpty) return;

    _isLoadingFeatures = true;
    _featuresError = null;
    _features = const [];
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: code,
      );
      if (!mounted) return;
      setState(() {
        _features = features;
        _featuresError = null;
        _hasLoadedOnce = true;
      });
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
    return category.replaceAll('_', ' ');
  }

  String _displayFeatureName(String featureName) {
    final parts = featureName.split('.');
    final rest = parts.length > 1 ? parts.sublist(1) : <String>[];
    final formatted = rest.map((s) => s.replaceAll('_', ' ')).join(' · ');
    return formatted.isEmpty ? featureName : formatted;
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
    });

    try {
      if (_articleCache.containsKey(feature.id)) {
        if (!mounted) return;
        setState(() => _isLoadingArticle = false);
      } else {
        final article = await GrammarCatalogService.getArticle(
          grammarCatalogId: feature.id,
          nativeLanguageCode: nativeCode,
        );
        _articleCache[feature.id] = article;
        if (!mounted) return;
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
      showDragHandle: true,
      builder: (ctx) {
        return _GrammarArticleView(
          article: article,
          feature: _selectedFeature,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (!widget.isCurrentTab) {
      return const SizedBox.shrink();
    }

    final hasLanguages = widget.learningLanguageCode != null &&
        widget.learningLanguageCode!.isNotEmpty &&
        widget.nativeLanguageCode != null &&
        widget.nativeLanguageCode!.isNotEmpty;

    if (!hasLanguages) {
      return const Center(child: CircularProgressIndicator());
    }

    _maybeLoadFeatures();

    final width = MediaQuery.sizeOf(context).width;
    final isWideLayout = width >= AppTypography.wideScreenBreakpoint;

    final groups = _buildGroups(_features);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget featureListPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<GrammarCatalogGroupBy>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: GrammarCatalogGroupBy.category,
                label: Text('Category'),
              ),
              ButtonSegment(
                value: GrammarCatalogGroupBy.cefr,
                label: Text('CEFR'),
              ),
            ],
            selected: {_groupBy},
            onSelectionChanged: (value) {
              if (value.isEmpty) return;
              setState(() {
                _groupBy = value.first;
              });
            },
          ),
        ),
        const SizedBox(height: 12),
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
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          itemCount: groups.length,
                          itemBuilder: (ctx, groupIndex) {
                            final g = groups[groupIndex];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              elevation: 0,
                              surfaceTintColor: Colors.transparent,
                              color: colorScheme.surfaceContainerHighest,
                              child: ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                childrenPadding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                initiallyExpanded: groupIndex == 0,
                                title: Text(
                                  _groupBy == GrammarCatalogGroupBy.category
                                      ? g.key
                                      : 'CEFR ${g.key}',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                trailing: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.7),
                                ),
                                children: [
                                  for (final f in g.items)
                                    InkWell(
                                      onTap: () => _openArticleForFeature(
                                        f,
                                        isWideLayout: isWideLayout,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        child: _FeatureRow(
                                          isSelected: _selectedFeature?.id ==
                                              f.id,
                                          categoryLabel:
                                              _categoryFromFeatureName(f.name),
                                          featureName: _displayFeatureName(f.name),
                                          cefr: f.cefr,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );

    if (!isWideLayout) {
      return featureListPanel;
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

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (categoryLabel != null) ...[
                      Chip(label: Text(categoryLabel)),
                      const SizedBox(width: 8),
                    ],
                    Chip(
                      label: Text(feature?.cefr ?? ''),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  feature != null
                      ? _displayFeatureName(feature.name)
                      : '',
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
                Expanded(
                  child: MarkdownBody(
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
                ),
              ],
            );
          },
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 0, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: featureListPanel),
          SizedBox(width: 16),
          SizedBox(width: 520, child: articlePanel),
        ],
      ),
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
    required this.isSelected,
    required this.categoryLabel,
    required this.featureName,
    required this.cefr,
  });

  final bool isSelected;
  final String categoryLabel;
  final String featureName;
  final String cefr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isSelected
            ? colorScheme.primaryContainer.withValues(alpha: 0.55)
            : Colors.transparent,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          Chip(
            label: Text(categoryLabel),
            backgroundColor: colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              featureName,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          Chip(
            label: Text(cefr),
            backgroundColor: colorScheme.surfaceContainerHighest,
          ),
        ],
      ),
    );
  }
}

class _GrammarArticleView extends StatelessWidget {
  const _GrammarArticleView({
    required this.article,
    required this.feature,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    String? categoryLabel;
    String? featureDisplayName;
    if (feature != null) {
      final parts = feature!.name.split('.');
      categoryLabel = parts.isNotEmpty ? parts.first.replaceAll('_', ' ') : null;
      final rest = parts.length > 1 ? parts.sublist(1) : <String>[];
      featureDisplayName = rest.map((s) => s.replaceAll('_', ' ')).join(' · ');
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      minChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (ctx, scrollController) {
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (categoryLabel != null) ...[
                    Chip(label: Text(categoryLabel)),
                    const SizedBox(width: 8),
                  ],
                  if (feature != null) Chip(label: Text(feature!.cefr)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                featureDisplayName ?? '',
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
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: MarkdownBody(
                    data: article.text,
                    selectable: true,
                    styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                      p: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.7,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

