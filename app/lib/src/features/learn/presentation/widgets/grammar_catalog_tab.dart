import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'grammar_catalog_tab_widgets.dart';

enum GrammarCatalogGroupBy {
  category,
  cefr,
}

class GrammarCatalogTab extends StatefulWidget {
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isCurrentTab;
  final int tutorialRunId;
  /// When embedded in a bottom sheet, use narrow layout and keep list interactive.
  final bool embedInSheet;
  /// For [DraggableSheetWrapper]: attach to the primary [ListView].
  final ScrollController? sheetScrollController;
  /// When true (grammar end drawer), open articles via nested [Navigator] instead of a bottom sheet.
  final bool inlineArticleNavigator;
  /// The nested [NavigatorState] from [Navigator.onGenerateInitialRoutes]; push/pop article routes here.
  final NavigatorState? grammarNavigator;

  /// Shell-persisted state when embedded in the grammar end drawer.
  final GrammarCatalogGroupBy groupBy;
  final ValueChanged<GrammarCatalogGroupBy>? onGroupByChanged;
  final Set<String> expandedGroupKeys;
  final ValueChanged<Set<String>>? onExpandedGroupKeysChanged;
  final int? restoreArticleCatalogId;
  final ValueChanged<int?>? onOpenArticleCatalogIdChanged;

  const GrammarCatalogTab({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isCurrentTab,
    required this.tutorialRunId,
    this.embedInSheet = false,
    this.sheetScrollController,
    this.inlineArticleNavigator = false,
    this.grammarNavigator,
    this.groupBy = GrammarCatalogGroupBy.category,
    this.onGroupByChanged,
    this.expandedGroupKeys = const {},
    this.onExpandedGroupKeysChanged,
    this.restoreArticleCatalogId,
    this.onOpenArticleCatalogIdChanged,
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

  GrammarCatalogGroupBy _internalGroupBy = GrammarCatalogGroupBy.category;
  final Set<String> _internalExpandedGroupKeys = <String>{};
  bool _didRestoreOpenArticle = false;

  /// Reserved [expandedGroupKeys] / [_internalExpandedGroupKeys] entry for the
  /// collapsible favorites block (must not collide with category/CEFR keys).
  static const String _kGrammarFavoritesGroupKey = 'grammar_favorites';

  GrammarCatalogGroupBy get _effectiveGroupBy =>
      widget.onGroupByChanged != null ? widget.groupBy : _internalGroupBy;

  Set<String> get _effectiveExpandedGroupKeys =>
      widget.onExpandedGroupKeysChanged != null
          ? widget.expandedGroupKeys
          : _internalExpandedGroupKeys;

  void _handleGroupExpansionChanged(String groupKey, bool expanded) {
    if (widget.onExpandedGroupKeysChanged != null) {
      final next = Set<String>.from(widget.expandedGroupKeys);
      if (expanded) {
        next.add(groupKey);
      } else {
        next.remove(groupKey);
      }
      widget.onExpandedGroupKeysChanged!(next);
    } else {
      setState(() {
        if (expanded) {
          _internalExpandedGroupKeys.add(groupKey);
        } else {
          _internalExpandedGroupKeys.remove(groupKey);
        }
      });
    }
  }

  void _setGroupBy(GrammarCatalogGroupBy next) {
    if (widget.onGroupByChanged != null) {
      widget.onGroupByChanged!(next);
    } else {
      setState(() => _internalGroupBy = next);
    }
  }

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

    if (widget.restoreArticleCatalogId != oldWidget.restoreArticleCatalogId) {
      _didRestoreOpenArticle = false;
    }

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
      _internalExpandedGroupKeys.clear();
    }

    if (widget.tutorialRunId != oldWidget.tutorialRunId) {
      _startGrammarTutorial();
    }

    if (widget.isCurrentTab || widget.embedInSheet) {
      _maybeLoadFeatures();
    }
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startGrammarTutorial() {
    void start() {
      if (!mounted) return;
      _tutorialStep = 0;
      _showGrammarTutorialStep();
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    final isBuildLocked = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (isBuildLocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => start());
      return;
    }
    start();
  }

  void _showGrammarTutorialStep() {
    if (!mounted) return;
    _removeTutorialOverlay();
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    final config = TutorialStepConfig(
      messages: const [
        'Explore the grammar catalog, switch grouping (Category/CEFR), and tap a feature to read its article.'
      ],
      keys: const [],
    );

    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        _tutorialStep = newStep;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showGrammarTutorialStep();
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
      _afterFeaturesReady();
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
      _afterFeaturesReady();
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

  void _afterFeaturesReady() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scheduleRestoreOpenArticle();
    });
  }

  /// Re-pushes the article route after the catalog loads (drawer was closed).
  void _scheduleRestoreOpenArticle() {
    if (!widget.inlineArticleNavigator) return;
    if (_didRestoreOpenArticle) return;
    final id = widget.restoreArticleCatalogId;
    if (id == null) return;
    if (_isLoadingFeatures || _features.isEmpty) return;

    GrammarCatalogFeature? found;
    for (final f in _features) {
      if (f.id == id) {
        found = f;
        break;
      }
    }

    _didRestoreOpenArticle = true;
    if (found == null) {
      widget.onOpenArticleCatalogIdChanged?.call(null);
      return;
    }

    final featureToOpen = found;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openArticleForFeature(featureToOpen, isWideLayout: false);
    });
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
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'A1':
        return isDarkTheme
            ? const Color(0xFF81C784)
            : const Color(0xFFC8E6C9); // Lighter pastel green
      case 'A2':
        return isDarkTheme
            ? const Color(0xFF66BB6A)
            : const Color(0xFFA5D6A7); // Darker pastel green
      case 'B1':
        return isDarkTheme
            ? const Color(0xFF64B5F6)
            : const Color(0xFFBBDEFB); // Lighter pastel blue
      case 'B2':
        return isDarkTheme
            ? const Color(0xFF42A5F5)
            : const Color(0xFF90CAF9); // Darker pastel blue
      case 'C1':
        return isDarkTheme
            ? const Color(0xFFFFD54F)
            : const Color(0xFFFFECB3); // Lighter pastel gold
      case 'C2':
        return isDarkTheme
            ? const Color(0xFFFFCA28)
            : const Color(0xFFFFE082); // Darker pastel gold
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _categoryPastelBg(String categoryLabel, ColorScheme colorScheme) {
    final normalized = categoryLabel.trim().toLowerCase().replaceAll('_', ' ');
    if (normalized.isEmpty) return colorScheme.surfaceContainerHighest;
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'phonology':
      case 'orthography':
      case 'ortography':
        return isDarkTheme
            ? const Color(0xFF66BB6A)
            : const Color(0xFFB7DCB8); // green
      case 'morphology':
      case 'morfology':
      case 'syntax':
      case 'lexicon semantics':
      case 'lexonsementix':
      case 'semantix':
        return isDarkTheme
            ? const Color(0xFF42A5F5)
            : const Color(0xFFA8CFF3); // blue
      case 'pragmatics':
      case 'discourse':
      case 'discours':
        return isDarkTheme
            ? const Color(0xFFFFCA28)
            : const Color(0xFFFFE7A0); // gold
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  IconData _cefrIcon(String cefr) {
    final normalized = cefr.trim().toUpperCase();
    if (normalized.startsWith('A')) return Icons.emoji_objects_rounded;
    if (normalized.startsWith('B')) return Icons.menu_book_rounded;
    if (normalized.startsWith('C')) return Icons.workspace_premium_rounded;
    return Icons.school_rounded;
  }

  String _cefrShortExplanation(String cefr) {
    switch (cefr.trim().toUpperCase()) {
      case 'A1':
        return 'Around 500 words and very basic grammar for simple phrases and questions.';
      case 'A2':
        return 'Around 1,000 words and core grammar for daily routines and short conversations.';
      case 'B1':
        return 'Around 2,000 words and connected grammar for opinions, past events, and plans.';
      case 'B2':
        return 'Around 4,000 words and stronger grammar for nuanced discussion and longer texts.';
      case 'C1':
        return 'Around 8,000 words and advanced grammar for precise, flexible communication.';
      case 'C2':
        return '10,000+ words and near-native grammar control across formal and informal contexts.';
      default:
        return 'Vocabulary and grammar depth scale with the CEFR level.';
    }
  }

  String _categoryShortExplanation(String categoryLabel) {
    final normalized =
        categoryLabel.trim().toLowerCase().replaceAll('_', ' ');
    switch (normalized) {
      case 'phonology':
        return 'Sound patterns: pronunciation, stress, rhythm, and intonation.';
      case 'orthography':
      case 'ortography':
        return 'Writing system rules: spelling, letters, punctuation, and capitalization.';
      case 'morphology':
      case 'morfology':
        return 'Word structure: roots, affixes, inflection, and word formation.';
      case 'syntax':
        return 'Sentence structure: word order, agreement, and clause patterns.';
      case 'lexicon semantics':
      case 'lexonsementix':
      case 'semantix':
        return 'Vocabulary and meaning: word choice, senses, and semantic relations.';
      case 'pragmatics':
        return 'Language in context: implied meaning, tone, politeness, and intent.';
      case 'discourse':
      case 'discours':
        return 'Connected communication: coherence, cohesion, and text-level structure.';
      default:
        return 'Related grammar topics grouped by linguistic domain.';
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
      final key = _effectiveGroupBy == GrammarCatalogGroupBy.category
          ? _categoryFromFeatureName(f.name)
          : f.cefr;
      map.putIfAbsent(key, () => <GrammarCatalogFeature>[]);
      map[key]!.add(f);
      if (!groupOrder.contains(key)) {
        groupOrder.add(key);
      }
    }

    if (_effectiveGroupBy == GrammarCatalogGroupBy.category) {
      const orderedCategories = <String>[
        'phonology',
        'orthography',
        'morphology',
        'syntax',
        'lexicon semantics',
        'discourse',
        'pragmatics',
      ];

      String normalizeCategory(String value) {
        final normalized = value.trim().toLowerCase().replaceAll('_', ' ');
        switch (normalized) {
          case 'orto':
          case 'ortography':
            return 'orthography';
          case 'morfology':
            return 'morphology';
          case 'lexonsementix':
          case 'lexsem':
          case 'semantix':
            return 'lexicon semantics';
          case 'phono':
            return 'phonology';
          case 'morpho':
            return 'morphology';
          default:
            return normalized;
        }
      }

      final orderIndex = <String, int>{
        for (int i = 0; i < orderedCategories.length; i++) orderedCategories[i]: i,
      };

      groupOrder.sort((a, b) {
        final aIndex = orderIndex[normalizeCategory(a)] ?? 999;
        final bIndex = orderIndex[normalizeCategory(b)] ?? 999;
        if (aIndex != bIndex) return aIndex.compareTo(bIndex);
        return a.compareTo(b);
      });
    }

    return [
      for (final key in groupOrder)
        _FeatureGroup(key: key, items: map[key] ?? const [])
    ];
  }

  /// Favorites ordered like walking [_buildGroups] and taking favorites in order.
  List<GrammarCatalogFeature> _favoriteFeaturesInGroupOrder() {
    final out = <GrammarCatalogFeature>[];
    for (final g in _buildGroups(_features)) {
      for (final f in g.items) {
        if (f.articleFavorite) {
          out.add(f);
        }
      }
    }
    return out;
  }

  /// Unread feature with the lowest [step]; null if every article is read.
  /// Features with null [step] rank after all numbered steps (same as API sort).
  GrammarCatalogFeature? _resumeLearningTrackFeature() {
    if (_features.isEmpty) return null;

    GrammarCatalogFeature? best;
    for (final f in _features) {
      if (f.articleRead) continue;
      if (best == null) {
        best = f;
        continue;
      }
      final fs = f.step;
      final bs = best.step;
      final bool fIsLower;
      if (fs != null && bs != null) {
        fIsLower = fs < bs;
      } else if (fs != null && bs == null) {
        fIsLower = true;
      } else if (fs == null && bs != null) {
        fIsLower = false;
      } else {
        fIsLower = false;
      }
      if (fIsLower) best = f;
    }
    return best;
  }

  void _patchFeatureFavorite(int grammarCatalogFeatureId, bool isFavorite) {
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null || nativeCode == null) {
      return;
    }
    final cacheKey =
        '${learningCode.toLowerCase()}@${nativeCode.toLowerCase()}';

    setState(() {
      GrammarCatalogFeature patch(GrammarCatalogFeature f) {
        if (f.id != grammarCatalogFeatureId) {
          return f;
        }
        if (f.articleFavorite == isFavorite) {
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
      }

      _features = _features.map(patch).toList();
      _featuresCacheByLearningAndNativeLang[cacheKey] = _features;
      final sel = _selectedFeature;
      if (sel != null && sel.id == grammarCatalogFeatureId) {
        _selectedFeature = patch(sel);
      }
    });
  }

  Widget _buildFavoritesSectionCard({
    required List<GrammarCatalogFeature> favs,
    required bool isWideLayout,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final c2Pastel = _cefrPastelBg('C2', colorScheme);
    // Same amber as C2 in [_cefrPastelBg] (dark theme branch).
    const c2GoldIcon = Color(0xFFFFCA28);

    final favoritesTitleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            l10n.grammarCatalogFavoritesSectionTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${favs.length}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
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
        child: _GrammarCatalogGroupExpansionTile(
          theme: theme,
          groupKey: _kGrammarFavoritesGroupKey,
          isExpanded: _effectiveExpandedGroupKeys
              .contains(_kGrammarFavoritesGroupKey),
          onExpandedChanged: (v) =>
              _handleGroupExpansionChanged(_kGrammarFavoritesGroupKey, v),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: c2Pastel.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(8),
                child: const Icon(
                  Icons.star_rounded,
                  size: 20,
                  color: c2GoldIcon,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    favoritesTitleRow,
                    const SizedBox(height: 2),
                    Text(
                      l10n.grammarCatalogFavoritesSectionSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          children: [
            if (favs.isNotEmpty)
              for (int i = 0; i < favs.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                  ),
                _FeatureRow(
                  onTap: () => _openArticleForFeature(
                    favs[i],
                    isWideLayout: isWideLayout,
                  ),
                  isSelected: _selectedFeature?.id == favs[i].id,
                  categoryLabel: _categoryFromFeatureName(favs[i].name),
                  cefr: favs[i].cefr,
                  showCategoryIcon:
                      _effectiveGroupBy == GrammarCatalogGroupBy.category,
                  title: favs[i].articleTitle,
                  description: favs[i].articleDescription,
                  isRead: favs[i].articleRead,
                  dimWhenRead: false,
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildResumeLearningSectionCard({
    required GrammarCatalogFeature feature,
    required bool isWideLayout,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final l10n = AppLocalizations.of(context)!;

    final noReads = !_features.any((f) => f.articleRead);
    final titleText = (noReads && feature.step == 1)
        ? l10n.grammarCatalogStartLearningSectionTitle
        : l10n.grammarCatalogResumeLearningSectionTitle;
    final titleRow = Text(
      titleText,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    const resumeCardRadius = 12.0;
    final outlineSoft =
        colorScheme.outline.withValues(alpha: 0.2);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(resumeCardRadius),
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
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(resumeCardRadius),
            side: BorderSide(color: outlineSoft, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: titleRow,
                ),
              ),
              _FeatureRow(
                onTap: () => _openArticleForFeature(
                  feature,
                  isWideLayout: isWideLayout,
                ),
                isSelected: _selectedFeature?.id == feature.id,
                categoryLabel: _categoryFromFeatureName(feature.name),
                cefr: feature.cefr,
                showCategoryIcon:
                    _effectiveGroupBy == GrammarCatalogGroupBy.category,
                title: feature.articleTitle,
                description: feature.articleDescription,
                isRead: feature.articleRead,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrammarGroupExpansionCard({
    required _FeatureGroup g,
    required bool isWideLayout,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final groupIsCategory =
        _effectiveGroupBy == GrammarCatalogGroupBy.category;

    final groupHeaderBg = groupIsCategory
        ? _categoryPastelBg(g.key, colorScheme)
        : _cefrPastelBg(g.key, colorScheme);

    final groupHeaderOnBg = _onPastelBg(groupHeaderBg, colorScheme);

    final groupHeaderLabel =
        groupIsCategory ? g.key : '${g.key} Level CEFR';
    final groupHeaderDescription = groupIsCategory
        ? _categoryShortExplanation(g.key)
        : _cefrShortExplanation(g.key);
    final readCountInGroup = g.items.where((f) => f.articleRead).length;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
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
        child: _GrammarCatalogGroupExpansionTile(
          theme: theme,
          groupKey: g.key,
          isExpanded: _effectiveExpandedGroupKeys.contains(g.key),
          onExpandedChanged: (v) => _handleGroupExpansionChanged(g.key, v),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: groupHeaderBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(8),
                child: Icon(
                  groupIsCategory ? _categoryIcon(g.key) : _cefrIcon(g.key),
                  size: 20,
                  color: groupHeaderOnBg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            groupHeaderLabel,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.grammarCatalogGroupReadProgress(
                            readCountInGroup,
                            g.items.length,
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      groupHeaderDescription,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          children: [
            for (int i = 0; i < g.items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  endIndent: 16,
                ),
              _FeatureRow(
                onTap: () => _openArticleForFeature(
                  g.items[i],
                  isWideLayout: isWideLayout,
                ),
                isSelected: _selectedFeature?.id == g.items[i].id,
                categoryLabel: _categoryFromFeatureName(g.items[i].name),
                cefr: g.items[i].cefr,
                showCategoryIcon:
                    _effectiveGroupBy == GrammarCatalogGroupBy.cefr,
                title: g.items[i].articleTitle,
                description: g.items[i].articleDescription,
                isRead: g.items[i].articleRead,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureListPrimaryContent({
    required List<_FeatureGroup> groups,
    required bool isWideLayout,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    if (_featuresError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Failed to load grammar catalog.\n$_featuresError',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_isLoadingFeatures && _features.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_features.isEmpty) {
      return const Center(child: Text('No grammar features found.'));
    }

    final favs = _favoriteFeaturesInGroupOrder();
    final resumeFeature = _resumeLearningTrackFeature();

    final groupWidgets = <Widget>[
      for (final g in groups)
        _buildGrammarGroupExpansionCard(
          g: g,
          isWideLayout: isWideLayout,
          theme: theme,
          colorScheme: colorScheme,
        ),
    ];

    return ListView(
      controller: widget.sheetScrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 78),
      children: [
        if (resumeFeature != null)
          _buildResumeLearningSectionCard(
            feature: resumeFeature,
            isWideLayout: isWideLayout,
            theme: theme,
            colorScheme: colorScheme,
          ),
        _buildFavoritesSectionCard(
          favs: favs,
          isWideLayout: isWideLayout,
          theme: theme,
          colorScheme: colorScheme,
        ),
        if (groups.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 6),
            child: Center(
              child: SizedBox(
                width: 52,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.outline.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(0.5),
                  ),
                ),
              ),
            ),
          ),
        ],
        ...groupWidgets,
      ],
    );
  }

  /// Next feature in [_features] list order (same as API `step` / YAML order).
  GrammarCatalogFeature? _nextFeatureInStepOrder(GrammarCatalogFeature? current) {
    if (current == null || _features.isEmpty) return null;
    final i = _features.indexWhere((f) => f.id == current.id);
    if (i < 0 || i + 1 >= _features.length) return null;
    return _features[i + 1];
  }

  Future<void> _openArticleForFeature(
    GrammarCatalogFeature feature, {
    required bool isWideLayout,
    bool replaceArticleRoute = false,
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
            _presentArticleNarrow(
              cached,
              replace: replaceArticleRoute,
              isWideLayout: isWideLayout,
            );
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
        _presentArticleNarrow(
          article,
          replace: replaceArticleRoute,
          isWideLayout: isWideLayout,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingArticle = false;
        _selectedArticle = null;
      });
    }
  }

  /// Updates [article_read] / [article_favorite] from the server without clearing
  /// the list or re-running the loading skeleton so expansion state and layout stay stable.
  Future<void> _refreshGrammarCatalogReadFlagsOnly() async {
    if (!mounted) return;
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null ||
        learningCode.isEmpty ||
        nativeCode == null ||
        nativeCode.isEmpty) {
      return;
    }
    if (_features.isEmpty) return;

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
    final cacheKey =
        '${learningCode.toLowerCase()}@${nativeCode.toLowerCase()}';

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

      _featuresCacheByLearningAndNativeLang[cacheKey] = _features;

      final selId = _selectedFeature?.id;
      if (selId != null) {
        final u = byId[selId];
        if (u != null && _selectedFeature != null) {
          final s = _selectedFeature!;
          if (s.articleRead != u.articleRead ||
              s.articleFavorite != u.articleFavorite) {
            _selectedFeature = GrammarCatalogFeature(
              id: s.id,
              name: s.name,
              articleTitle: s.articleTitle,
              articleDescription: s.articleDescription,
              cefr: s.cefr,
              lemmaCount: s.lemmaCount,
              step: s.step,
              articleRead: u.articleRead,
              articleFavorite: u.articleFavorite,
            );
          }
        }
      }

      final art = _selectedArticle;
      if (art != null && selId != null) {
        final u = byId[selId];
        if (u != null && art.articleRead != u.articleRead) {
          _selectedArticle = GrammarArticle(
            id: art.id,
            title: art.title,
            description: art.description,
            text: art.text,
            totalReadSeconds: art.totalReadSeconds,
            articleRead: u.articleRead,
          );
        }
      }
    });
  }

  void _showArticleBottomSheet(GrammarArticle article) {
    final next = _nextFeatureInStepOrder(_selectedFeature);
    showGrammarArticleBottomSheet(
      context: context,
      article: article,
      feature: _selectedFeature,
      taggedLemmas: _selectedTaggedLemmas?.lemmas ?? const [],
      isLoadingTaggedLemmas: _isLoadingTaggedLemmas,
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
      onReadingStopped: _refreshGrammarCatalogReadFlagsOnly,
      onFavoriteChanged: (isFavorite) {
        final id = _selectedFeature?.id;
        if (id != null) {
          _patchFeatureFavorite(id, isFavorite);
        }
      },
      nextFeature: next,
      onGoToNextArticle: next != null
          ? () {
              Navigator.of(context).pop();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _openArticleForFeature(next, isWideLayout: false);
              });
            }
          : null,
    );
  }

  void _presentArticleNarrow(
    GrammarArticle article, {
    bool replace = false,
    required bool isWideLayout,
  }) {
    if (widget.inlineArticleNavigator) {
      final nestedNav = widget.grammarNavigator;
      // [PageRouteBuilder] instead of [CupertinoPageRoute]: Cupertino installs a
      // leading-edge horizontal drag recognizer that can win the gesture arena over
      // the article back control; same slide transition without that listener.
      final route = PageRouteBuilder<void>(
        settings: RouteSettings(
          name: 'grammar_article',
          arguments: _selectedFeature?.id,
        ),
        // Let the catalog route paint in the gap while the article is dragged back,
        // same idea as a drawer sliding over the scaffold (see [GrammarArticleRoutePage]).
        opaque: false,
        barrierColor: Colors.transparent,
        barrierDismissible: false,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) {
          return GrammarArticleRoutePage(
            article: article,
            feature: _selectedFeature,
            taggedLemmas: _selectedTaggedLemmas?.lemmas ?? const [],
            isLoadingTaggedLemmas: _isLoadingTaggedLemmas,
            learningLanguageCode: widget.learningLanguageCode,
            nativeLanguageCode: widget.nativeLanguageCode,
            grammarNavigator: nestedNav,
            onReadingStopped: _refreshGrammarCatalogReadFlagsOnly,
            nextFeature: _nextFeatureInStepOrder(_selectedFeature),
            onGoToNextArticle: () {
              final next = _nextFeatureInStepOrder(_selectedFeature);
              if (next != null) {
                _openArticleForFeature(
                  next,
                  isWideLayout: isWideLayout,
                  replaceArticleRoute: true,
                );
              }
            },
            onFavoriteChanged: (isFavorite) {
              final id = _selectedFeature?.id;
              if (id != null) {
                _patchFeatureFavorite(id, isFavorite);
              }
            },
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      );
      if (nestedNav != null) {
        if (replace) {
          nestedNav.pushReplacement(route);
        } else {
          nestedNav.push(route);
        }
      } else {
        if (replace) {
          Navigator.of(context).pushReplacement(route);
        } else {
          Navigator.of(context).push(route);
        }
      }
      return;
    }
    _showArticleBottomSheet(article);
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

    // Only fetch when the tab is visible or the sheet is open.
    if (widget.isCurrentTab || widget.embedInSheet) {
      _maybeLoadFeatures();
    }

    final width = MediaQuery.sizeOf(context).width;
    final isWideLayout =
        !widget.embedInSheet && width >= AppTypography.wideScreenBreakpoint;

    final tabActive = widget.isCurrentTab || widget.embedInSheet;

    final groups = _buildGroups(_features);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final featureListPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _buildFeatureListPrimaryContent(
            groups: groups,
            isWideLayout: isWideLayout,
            theme: theme,
            colorScheme: colorScheme,
          ),
        ),
      ],
    );

    Widget buildToggleFab() {
      final isCefr = _effectiveGroupBy == GrammarCatalogGroupBy.cefr;
      final icon = isCefr ? Icons.category_rounded : Icons.trending_up_rounded;
      final tooltip = isCefr ? 'Switch to Category View' : 'Switch to CEFR View';
      return FloatingActionButton.small(
        heroTag: 'grammar_catalog_group_by_fab',
        backgroundColor: colorScheme.surfaceContainerHighest,
        foregroundColor: colorScheme.onSurface,
        onPressed: () {
          _setGroupBy(
            isCefr
                ? GrammarCatalogGroupBy.category
                : GrammarCatalogGroupBy.cefr,
          );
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
            offstage: !tabActive,
            child: IgnorePointer(
              ignoring: !tabActive,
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

            final nextInStep = _nextFeatureInStepOrder(feature);

            final wideArticleColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Opacity(
                          opacity: article.articleRead ? 0.45 : 1,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (categoryLabel != null) ...[
                                Chip(
                                  avatar: Icon(
                                    _categoryIcon(categoryLabel),
                                    size: 18,
                                  ),
                                  label: Text(categoryLabel),
                                ),
                              ],
                              Chip(
                                avatar: Icon(
                                  _cefrIcon(feature?.cefr ?? ''),
                                  size: 16,
                                  color: cefrOnBg,
                                ),
                                label: Text(feature?.cefr ?? ''),
                                backgroundColor: cefrBg,
                                labelStyle: theme.textTheme.labelSmall
                                    ?.copyWith(
                                  color: cefrOnBg,
                                  fontWeight: FontWeight.w800,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        GrammarLemmaCarousel(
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
                          styleSheet:
                              MarkdownStyleSheet.fromTheme(theme).copyWith(
                            p: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.7,
                            ),
                            a: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        GrammarArticleActionsBar(
                          article: article,
                          feature: feature,
                          nextFeature: nextInStep,
                          onGoToNextArticle: nextInStep != null
                              ? () => _openArticleForFeature(
                                    nextInStep,
                                    isWideLayout: true,
                                  )
                              : null,
                          onFavoriteChanged: feature != null
                              ? (v) => _patchFeatureFavorite(feature.id, v)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
            if (article.id <= 0) {
              return wideArticleColumn;
            }
            return GrammarArticleReadHost(
              grammarArticleId: article.id,
              onReadingStopped: _refreshGrammarCatalogReadFlagsOnly,
              child: wideArticleColumn,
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
                  offstage: !tabActive,
                  child: IgnorePointer(
                    ignoring: !tabActive,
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

