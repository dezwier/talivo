part of 'grammar_catalog_tab.dart';

/// Article-presentation glue for [_GrammarCatalogTabState].
///
/// Routes selected articles either through a bottom sheet (narrow layout) or
/// the inline drawer-side [Navigator]. Kept as a `part` so the State class
/// stays focused on data + the build tree.
extension _GrammarCatalogTabArticle on _GrammarCatalogTabState {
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
}
