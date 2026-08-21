import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_request_scope.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/screens/guide_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_cefr_path_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_favorites_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_header_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_show.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom-nav Course tab: CEFR goose boards over the grammar-catalog articles.
class CourseScreen extends StatelessWidget {
  const CourseScreen({
    super.key,
    this.isCurrentTab = true,
  });

  /// When false, catalog loading is deferred until the tab is first shown.
  final bool isCurrentTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.watch<AuthProvider>().currentUser;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          title: l10n.navCourse,
          description: l10n.courseScreenDescription,
          icon: Icons.route_rounded,
        ),
        Expanded(
          child: _CourseBody(
            key: ValueKey<String>(
              'course-${user?.id}-${user?.langLearning}-${user?.langNative}',
            ),
            userId: user?.id,
            learningLanguageCode: user?.langLearning,
            nativeLanguageCode: user?.langNative,
            isOnline: isOnline,
            isCurrentTab: isCurrentTab,
          ),
        ),
      ],
    );
  }
}

class _CourseBody extends StatefulWidget {
  const _CourseBody({
    super.key,
    required this.userId,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isOnline,
    required this.isCurrentTab,
  });

  final int? userId;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isOnline;
  final bool isCurrentTab;

  @override
  State<_CourseBody> createState() => _CourseBodyState();
}

class _CourseBodyState extends State<_CourseBody> {
  bool _isLoading = false;
  String? _error;
  List<GrammarCatalogFeature> _features = const [];
  String? _lastPairKey;
  String? _selectedCefr;
  int? _selectedFeatureId;
  GrammarArticleDisplay? _openArticle;

  @override
  void initState() {
    super.initState();
    if (widget.isCurrentTab) {
      _isLoading = true;
      _loadFeaturesIfNeeded();
    }
  }

  GrammarCatalogRequestScope? get _currentScope =>
      GrammarCatalogRequestScope.tryParse(
        userId: widget.userId,
        learningLanguageCode: widget.learningLanguageCode,
        nativeLanguageCode: widget.nativeLanguageCode,
      );

  @override
  void didUpdateWidget(covariant _CourseBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final languagesChanged =
        oldWidget.learningLanguageCode != widget.learningLanguageCode ||
            oldWidget.nativeLanguageCode != widget.nativeLanguageCode;
    final userChanged = oldWidget.userId != widget.userId;
    if (languagesChanged || userChanged) {
      _lastPairKey = null;
      _features = const [];
      _openArticle = null;
      _selectedFeatureId = null;
      _selectedCefr = null;
    }
    if (widget.isCurrentTab &&
        (languagesChanged || userChanged || !oldWidget.isCurrentTab)) {
      if (languagesChanged || userChanged || _features.isEmpty) {
        _isLoading = true;
      }
      _loadFeaturesIfNeeded(force: languagesChanged || userChanged);
    }
  }

  Future<void> _loadFeaturesIfNeeded({bool force = false}) async {
    if (!widget.isCurrentTab) return;
    final requestScope = _currentScope;
    if (requestScope == null) {
      if (!mounted) return;
      setState(() {
        _features = const [];
        _error = null;
        _lastPairKey = null;
        _isLoading = false;
        _selectedCefr = null;
        _openArticle = null;
        _selectedFeatureId = null;
      });
      return;
    }
    if (!force &&
        _lastPairKey == requestScope.cacheKey &&
        _features.isNotEmpty) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _lastPairKey = requestScope.cacheKey;
    });
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: requestScope.learningLanguageCode,
        nativeLanguageCode: requestScope.nativeLanguageCode,
        userId: requestScope.userId,
      );
      if (!mounted) return;
      if (!requestScope.matches(_currentScope)) return;
      setState(() {
        _features = features;
        _selectedCefr = courseCurrentCefr(buildCourseCefrLevels(features));
      });
    } catch (e) {
      if (!mounted) return;
      if (!requestScope.matches(_currentScope)) return;
      setState(() {
        _error = e.toString();
        _features = const [];
      });
    } finally {
      if (mounted && requestScope.matches(_currentScope)) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshReadFlagsOnly() async {
    if (!mounted) return;
    final requestScope = _currentScope;
    if (requestScope == null || _features.isEmpty) {
      return;
    }

    List<GrammarCatalogFeature> fresh;
    try {
      fresh = await GrammarCatalogService.getFeatures(
        learningLanguageCode: requestScope.learningLanguageCode,
        nativeLanguageCode: requestScope.nativeLanguageCode,
        userId: requestScope.userId,
      );
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (!requestScope.matches(_currentScope)) return;

    final byId = {for (final f in fresh) f.id: f};
    setState(() {
      _features = _features.map((f) {
        final u = byId[f.id];
        if (u == null) return f;
        if (f.articleRead == u.articleRead &&
            f.articleFavorite == u.articleFavorite) {
          return f;
        }
        return f.copyWith(
          articleRead: u.articleRead,
          articleFavorite: u.articleFavorite,
        );
      }).toList();
      _followCurrentLevelIfSelectedCompleted();
    });
  }

  void _followCurrentLevelIfSelectedCompleted() {
    final levels = buildCourseCefrLevels(_features);
    final current = courseCurrentCefr(levels);
    if (current == null) return;
    final selected = _selectedCefr;
    if (selected == null) {
      _selectedCefr = current;
      return;
    }
    CourseCefrLevel? selectedLevel;
    for (final level in levels) {
      if (level.cefr == selected) {
        selectedLevel = level;
        break;
      }
    }
    if (selectedLevel != null && selectedLevel.isComplete) {
      _selectedCefr = current;
    }
  }

  void _patchFeatureRead(int grammarCatalogFeatureId, bool articleRead) {
    setState(() {
      _features = _features.map((f) {
        if (f.id != grammarCatalogFeatureId || f.articleRead == articleRead) {
          return f;
        }
        return f.copyWith(articleRead: articleRead);
      }).toList();
      _followCurrentLevelIfSelectedCompleted();
    });
  }

  void _patchFeatureFavorite(int grammarCatalogFeatureId, bool isFavorite) {
    setState(() {
      _features = _features.map((f) {
        if (f.id != grammarCatalogFeatureId ||
            f.articleFavorite == isFavorite) {
          return f;
        }
        return f.copyWith(articleFavorite: isFavorite);
      }).toList();
    });
  }

  Future<void> _onArticleReadStateChanged() async {
    await _refreshReadFlagsOnly();
  }

  Future<void> _openFeature(GrammarCatalogFeature feature) async {
    final requestScope = _currentScope;
    if (requestScope == null || !widget.isOnline) return;
    final featureId = feature.id;
    setState(() => _selectedFeatureId = featureId);
    final display = await loadGrammarArticleDisplay(
      grammarCatalogId: featureId,
      nativeLanguageCode: requestScope.nativeLanguageCode,
      learningLanguageCode: requestScope.learningLanguageCode,
      userId: requestScope.userId,
      feature: feature,
    );
    if (!mounted) return;
    if (!requestScope.matches(_currentScope)) return;
    setState(() => _openArticle = display);
  }

  void _onLockedTap(List<CourseCefrLevel> levels, String cefr) {
    final hint = courseUnlockHint(cefr, levels);
    if (hint == null) return;
    final l10n = AppLocalizations.of(context)!;
    AppSnackbar.showWarning(
      context,
      l10n.courseLevelLocked(hint.level, hint.nextLevel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final levels = buildCourseCefrLevels(_features);
    final currentCefr = courseCurrentCefr(levels);
    final selectedCefr = _selectedCefr ?? currentCefr;
    final favs = favoriteGrammarCatalogFeaturesInGroupOrder(
      _features,
      GrammarCatalogGroupBy.cefr,
    );

    final openArticle = _openArticle;
    return Stack(
      fit: StackFit.expand,
      children: [
        AppRefreshIndicator(
          onRefresh: () => _loadFeaturesIfNeeded(force: true),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CourseTitleRow(
                  favorites: favs,
                  selectedFeatureId: _selectedFeatureId,
                  onOpenCatalog: () =>
                      unawaited(GuideScreen.openAsRoute(context)),
                  onOpenFavorite: _openFeature,
                ),
                const SizedBox(height: 12),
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
                if (_isLoading && _features.isEmpty)
                  const Expanded(child: CourseLoadingPlaceholder())
                else if (_features.isEmpty)
                  Expanded(
                    child: Center(
                      child: Text(
                        l10n.guideCatalogEmpty,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: CourseCefrPathCard(
                      levels: levels,
                      selectedCefr: selectedCefr,
                      currentCefr: currentCefr,
                      selectedFeatureId: _selectedFeatureId,
                      onSelectedCefr: (cefr) {
                        setState(() => _selectedCefr = cefr);
                      },
                      onOpenFeature: _openFeature,
                      onLockedTap: (cefr) => _onLockedTap(levels, cefr),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (openArticle != null)
          GrammarArticleScreen(
            article: openArticle.article,
            feature: openArticle.feature,
            taggedLemmas: openArticle.taggedLemmas,
            learningLanguageCode: widget.learningLanguageCode,
            nativeLanguageCode: widget.nativeLanguageCode,
            onDismiss: () => setState(() => _openArticle = null),
            onReadingStopped: () {
              unawaited(_onArticleReadStateChanged());
            },
            onReadChanged: (read) {
              _patchFeatureRead(openArticle.article.id, read);
            },
            onReadMutationApplied: () {
              unawaited(_onArticleReadStateChanged());
            },
            onFavoriteChanged: (favorite) {
              _patchFeatureFavorite(openArticle.article.id, favorite);
            },
          ),
      ],
    );
  }
}

class _CourseTitleRow extends StatelessWidget {
  const _CourseTitleRow({
    required this.favorites,
    required this.selectedFeatureId,
    required this.onOpenCatalog,
    required this.onOpenFavorite,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final VoidCallback onOpenCatalog;
  final ValueChanged<GrammarCatalogFeature> onOpenFavorite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.route_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.navCourse,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        CourseFavoritesButton(
          favorites: favorites,
          selectedFeatureId: selectedFeatureId,
          onOpenFeature: onOpenFavorite,
        ),
        const SizedBox(width: 8),
        CourseHeaderActionButton(
          icon: Icons.menu_book_outlined,
          label: l10n.courseOpenCatalog,
          onPressed: onOpenCatalog,
        ),
      ],
    );
  }
}
