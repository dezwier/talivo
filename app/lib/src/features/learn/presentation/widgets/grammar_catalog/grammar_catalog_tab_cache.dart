part of 'grammar_catalog_tab.dart';

/// In-place patching of cached features/articles for [_GrammarCatalogTabState].
///
/// All mutations route through [_mutateGrammarCatalogState] so that the
/// extension stays free of `invalid_use_of_protected_member` warnings.
extension _GrammarCatalogTabCache on _GrammarCatalogTabState {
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

    _mutateGrammarCatalogState(() {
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

      _GrammarCatalogTabState
          ._featuresCacheByLearningAndNativeLang[cacheKey] = _features;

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
        final globalCached =
            _GrammarCatalogTabState._articleCacheByNativeAndFeatureId[nk];
        if (u != null &&
            globalCached != null &&
            globalCached.articleRead != u.articleRead) {
          _GrammarCatalogTabState._articleCacheByNativeAndFeatureId[nk] =
              GrammarArticle(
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

    _mutateGrammarCatalogState(() {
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
      _GrammarCatalogTabState
          ._featuresCacheByLearningAndNativeLang[cacheKey] = _features;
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

    _mutateGrammarCatalogState(() {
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
      _GrammarCatalogTabState
          ._featuresCacheByLearningAndNativeLang[cacheKey] = _features;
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
          totalReadSeconds: articleRead ? art.totalReadSeconds : 0,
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
          totalReadSeconds: articleRead ? cachedArt.totalReadSeconds : 0,
          articleRead: articleRead,
        );
      }
      final globalArt = _GrammarCatalogTabState
          ._articleCacheByNativeAndFeatureId[articleByFeatureCacheKey];
      if (globalArt != null && globalArt.articleRead != articleRead) {
        _GrammarCatalogTabState
                ._articleCacheByNativeAndFeatureId[articleByFeatureCacheKey] =
            GrammarArticle(
          id: globalArt.id,
          title: globalArt.title,
          description: globalArt.description,
          text: globalArt.text,
          totalReadSeconds: articleRead ? globalArt.totalReadSeconds : 0,
          articleRead: articleRead,
        );
      }
    });
  }

  void _onGrammarArticleReadMutationApplied() {
    unawaited(_refreshGrammarCatalogReadFlagsOnly());
  }
}
