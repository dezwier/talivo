import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_list.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by_fab.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_wide_article_panel.dart';

export 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';

/// Wait after the feature list has painted before auto-opening a restored article
/// (drawer reopened with [GrammarCatalogTab.restoreArticleCatalogId] set). Tune for
/// drawer motion vs snappiness.
const Duration kGrammarCatalogRestoreArticleDelay = Duration(milliseconds: 320);

class GrammarCatalogTab extends StatefulWidget {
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
    this.restoreOpenArticleDelay = kGrammarCatalogRestoreArticleDelay,
  });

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
  /// Applied only when [inlineArticleNavigator] and [restoreArticleCatalogId] reopen an article.
  final Duration restoreOpenArticleDelay;

  @override
  State<GrammarCatalogTab> createState() => _GrammarCatalogTabState();
}

class _GrammarCatalogTabState extends State<GrammarCatalogTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static final Map<String, List<GrammarCatalogFeature>>
      _featuresCacheByLearningAndNativeLang =
      <String, List<GrammarCatalogFeature>>{};
  static final Map<String, GrammarArticle> _articleCacheByNativeAndFeatureId =
      <String, GrammarArticle>{};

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
  int _openArticleRequestToken = 0;

  GrammarCatalogGroupBy get _effectiveGroupBy =>
      widget.onGroupByChanged != null ? widget.groupBy : _internalGroupBy;

  Set<String> get _effectiveExpandedGroupKeys =>
      widget.onExpandedGroupKeysChanged != null
          ? widget.expandedGroupKeys
          : _internalExpandedGroupKeys;

  String _userCacheScopeKey() {
    final userId = Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
    return userId?.toString() ?? 'guest';
  }

  void _handleGroupExpansionChanged(String groupKey, bool expanded) {
    if (widget.onExpandedGroupKeysChanged != null) {
      final next = Set<String>.from(widget.expandedGroupKeys);
      final wasExpanded = next.contains(groupKey);
      if (wasExpanded == expanded) return;
      if (expanded) {
        next.add(groupKey);
      } else {
        next.remove(groupKey);
      }
      widget.onExpandedGroupKeysChanged!(next);
    } else {
      final wasExpanded = _internalExpandedGroupKeys.contains(groupKey);
      if (wasExpanded == expanded) return;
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
    if (_effectiveGroupBy == next) return;
    if (widget.onGroupByChanged != null) {
      widget.onGroupByChanged!(next);
    } else {
      setState(() => _internalGroupBy = next);
    }
  }

  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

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
        'Explore the language features catalog, switch grouping (Category/CEFR), and tap a feature to read its article.'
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
    final cacheKey =
        '${_userCacheScopeKey()}@$normalizedLearningCode@$normalizedNativeCode';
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
    void openRestoredArticle() {
      if (!mounted) return;
      _openArticleForFeature(featureToOpen, isWideLayout: false);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final delay = widget.restoreOpenArticleDelay;
      if (delay <= Duration.zero) {
        openRestoredArticle();
      } else {
        Future<void>.delayed(delay, openRestoredArticle);
      }
    });
  }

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
    final requestToken = ++_openArticleRequestToken;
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
        if (requestToken != _openArticleRequestToken) return;
        if (!mounted) return;
        setState(() => _isLoadingArticle = false);
      } else {
        final normalizedNativeCode = nativeCode.toLowerCase();
        final articleCacheKey =
            '${_userCacheScopeKey()}@${feature.id}@$normalizedNativeCode';

        final cached = _articleCacheByNativeAndFeatureId[articleCacheKey];
        if (cached != null) {
          _articleCache[feature.id] = cached;
          if (requestToken != _openArticleRequestToken) return;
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
        if (requestToken != _openArticleRequestToken) return;
        if (!mounted) return;

        _articleCacheByNativeAndFeatureId[articleCacheKey] = article;
        setState(() {
          _selectedArticle = article;
          _isLoadingArticle = false;
        });
      }

      if (!mounted) return;
      if (requestToken != _openArticleRequestToken) return;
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
      if (requestToken != _openArticleRequestToken) return;
      if (!mounted) return;
      setState(() {
        _isLoadingArticle = false;
        _selectedArticle = null;
      });
    }
  }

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
        '${_userCacheScopeKey()}@${learningCode.toLowerCase()}@${nativeCode.toLowerCase()}';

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

      if (selId != null) {
        final u = byId[selId];
        final cached = _articleCache[selId];
        if (u != null &&
            cached != null &&
            cached.articleRead != u.articleRead) {
          _articleCache[selId] = GrammarArticle(
            id: cached.id,
            title: cached.title,
            description: cached.description,
            text: cached.text,
            totalReadSeconds: cached.totalReadSeconds,
            articleRead: u.articleRead,
          );
        }
        final nk = '${_userCacheScopeKey()}@$selId@${nativeCode.toLowerCase()}';
        final globalCached = _articleCacheByNativeAndFeatureId[nk];
        if (u != null &&
            globalCached != null &&
            globalCached.articleRead != u.articleRead) {
          _articleCacheByNativeAndFeatureId[nk] = GrammarArticle(
            id: globalCached.id,
            title: globalCached.title,
            description: globalCached.description,
            text: globalCached.text,
            totalReadSeconds: globalCached.totalReadSeconds,
            articleRead: u.articleRead,
          );
        }
      }
    });
  }

  void _patchFeatureFavorite(int grammarCatalogFeatureId, bool isFavorite) {
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null || nativeCode == null) {
      return;
    }
    final cacheKey =
        '${_userCacheScopeKey()}@${learningCode.toLowerCase()}@${nativeCode.toLowerCase()}';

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

  void _patchFeatureRead(int grammarCatalogFeatureId, bool articleRead) {
    final learningCode = widget.learningLanguageCode?.trim();
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (learningCode == null ||
        learningCode.isEmpty ||
        nativeCode == null ||
        nativeCode.isEmpty) {
      return;
    }
    final cacheKey =
        '${_userCacheScopeKey()}@${learningCode.toLowerCase()}@${nativeCode.toLowerCase()}';
    final nativeLower = nativeCode.toLowerCase();
    final articleByFeatureCacheKey =
        '${_userCacheScopeKey()}@$grammarCatalogFeatureId@$nativeLower';

    setState(() {
      GrammarCatalogFeature patch(GrammarCatalogFeature f) {
        if (f.id != grammarCatalogFeatureId) {
          return f;
        }
        if (f.articleRead == articleRead) {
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
      }

      _features = _features.map(patch).toList();
      _featuresCacheByLearningAndNativeLang[cacheKey] = _features;
      final sel = _selectedFeature;
      if (sel != null && sel.id == grammarCatalogFeatureId) {
        _selectedFeature = patch(sel);
      }

      final art = _selectedArticle;
      final patchedSel = _selectedFeature;
      if (art != null &&
          patchedSel != null &&
          patchedSel.id == grammarCatalogFeatureId &&
          art.articleRead != articleRead) {
        _selectedArticle = GrammarArticle(
          id: art.id,
          title: art.title,
          description: art.description,
          text: art.text,
          totalReadSeconds:
              articleRead ? art.totalReadSeconds : 0,
          articleRead: articleRead,
        );
      }

      final cachedArt = _articleCache[grammarCatalogFeatureId];
      if (cachedArt != null && cachedArt.articleRead != articleRead) {
        _articleCache[grammarCatalogFeatureId] = GrammarArticle(
          id: cachedArt.id,
          title: cachedArt.title,
          description: cachedArt.description,
          text: cachedArt.text,
          totalReadSeconds:
              articleRead ? cachedArt.totalReadSeconds : 0,
          articleRead: articleRead,
        );
      }
      final globalArt = _articleCacheByNativeAndFeatureId[articleByFeatureCacheKey];
      if (globalArt != null && globalArt.articleRead != articleRead) {
        _articleCacheByNativeAndFeatureId[articleByFeatureCacheKey] =
            GrammarArticle(
          id: globalArt.id,
          title: globalArt.title,
          description: globalArt.description,
          text: globalArt.text,
          totalReadSeconds:
              articleRead ? globalArt.totalReadSeconds : 0,
          articleRead: articleRead,
        );
      }
    });
  }

  void _onGrammarArticleReadMutationApplied() {
    unawaited(_refreshGrammarCatalogReadFlagsOnly());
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
      onReadChanged: (read) {
        final id = _selectedFeature?.id;
        if (id != null) {
          _patchFeatureRead(id, read);
        }
      },
      onReadMutationApplied: _onGrammarArticleReadMutationApplied,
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
      final route = PageRouteBuilder<void>(
        settings: RouteSettings(
          name: 'grammar_article',
          arguments: _selectedFeature?.id,
        ),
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
            onReadChanged: (read) {
              final id = _selectedFeature?.id;
              if (id != null) {
                _patchFeatureRead(id, read);
              }
            },
            onReadMutationApplied: _onGrammarArticleReadMutationApplied,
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

    if (widget.isCurrentTab || widget.embedInSheet) {
      _maybeLoadFeatures();
    }

    final width = MediaQuery.sizeOf(context).width;
    final isWideLayout =
        !widget.embedInSheet && width >= AppTypography.wideScreenBreakpoint;

    final tabActive = widget.isCurrentTab || widget.embedInSheet;

    final groups =
        buildGrammarCatalogFeatureGroups(_features, _effectiveGroupBy);

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final featureListPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GrammarCatalogFeatureList(
            featuresError: _featuresError,
            isLoadingFeatures: _isLoadingFeatures,
            features: _features,
            groups: groups,
            scrollController: widget.sheetScrollController,
            resumeFeature: grammarCatalogResumeLearningTrackFeature(_features),
            favs: favoriteGrammarCatalogFeaturesInGroupOrder(
              _features,
              _effectiveGroupBy,
            ),
            groupBy: _effectiveGroupBy,
            expandedGroupKeys: _effectiveExpandedGroupKeys,
            onGroupExpansionChanged: _handleGroupExpansionChanged,
            selectedFeatureId: _selectedFeature?.id,
            onOpenFeature: (f) =>
                _openArticleForFeature(f, isWideLayout: isWideLayout),
            theme: theme,
            colorScheme: colorScheme,
          ),
        ),
      ],
    );

    final fabPositioned = Positioned(
      right: 12,
      bottom: MediaQuery.of(context).padding.bottom + 12,
      child: GrammarCatalogGroupByFab(
        groupBy: _effectiveGroupBy,
        onSetGroupBy: _setGroupBy,
        colorScheme: colorScheme,
      ),
    );

    if (!isWideLayout) {
      return Stack(
        children: [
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

    final articlePanel = GrammarCatalogWideArticlePanel(
      theme: theme,
      colorScheme: colorScheme,
      isLoadingArticle: _isLoadingArticle,
      article: _selectedArticle,
      feature: _selectedFeature,
      taggedLemmas: _selectedTaggedLemmas?.lemmas ?? const [],
      isLoadingTaggedLemmas: _isLoadingTaggedLemmas,
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
      nextFeatureInStep: _nextFeatureInStepOrder(_selectedFeature),
      onOpenFeatureWide: (f) =>
          _openArticleForFeature(f, isWideLayout: true),
      onPatchFavorite: _patchFeatureFavorite,
      onPatchRead: _patchFeatureRead,
      onReadingStopped: _refreshGrammarCatalogReadFlagsOnly,
      onReadMutationApplied: _onGrammarArticleReadMutationApplied,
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
