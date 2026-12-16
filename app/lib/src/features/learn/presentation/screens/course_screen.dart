import 'dart:async';

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/screens/guide_screen.dart';
import 'package:archipelago/src/features/learn/data/course_practice_filter_store.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_cefr_path_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_actions.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_latest_model_prompt.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_next_step_card.dart';
import 'package:archipelago/src/features/learn/domain/course_practice_filter.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_filter_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_progress_store.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_questions.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_show.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

part 'course_screen_tutorial.dart';

/// Bottom-nav Course tab: CEFR goose boards over the grammar-catalog articles.
class CourseScreen extends StatefulWidget {
  const CourseScreen({
    super.key,
    this.isCurrentTab = true,
  });

  /// When false, catalog loading is deferred until the tab is first shown.
  final bool isCurrentTab;

  @override
  State<CourseScreen> createState() => CourseScreenState();
}

class CourseScreenState extends State<CourseScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Scrolls the course path back to the start when the Course tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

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
          child: AppSnackbarHost(
            child: _CourseBody(
              userId: user?.id,
              learningLanguageCode: user?.langLearning,
              nativeLanguageCode: user?.langNative,
              isOnline: isOnline,
              isCurrentTab: widget.isCurrentTab,
              scrollController: _scrollController,
            ),
          ),
        ),
      ],
    );
  }
}

class _CourseBody extends StatefulWidget {
  const _CourseBody({
    required this.userId,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.isOnline,
    required this.isCurrentTab,
    required this.scrollController,
  });

  final int? userId;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final bool isOnline;
  final bool isCurrentTab;
  final ScrollController scrollController;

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
  bool _openArticlePaged = true;
  bool _openArticleQuizOnly = false;
  String? _openPracticeKey;
  Set<String> _completedPracticeKeys = {};
  String? _startingHub;
  int _startHubToken = 0;
  CoursePracticeFilter _practiceFilter = CoursePracticeFilter.empty;
  static const _filterStore = CoursePracticeFilterStore();
  final GlobalKey _tutorialNextKey = GlobalKey();
  final GlobalKey _tutorialPracticeKey = GlobalKey();
  final GlobalKey _tutorialCatalogKey = GlobalKey();
  final GlobalKey _tutorialFavoritesKey = GlobalKey();
  final GlobalKey _tutorialPathKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

  @override
  void initState() {
    super.initState();
    GrammarCatalogService.courseModelChanged.addListener(_onCourseModelChanged);
    if (widget.isCurrentTab) {
      _isLoading = true;
      _loadFeaturesIfNeeded();
      unawaited(_loadPracticeProgress());
      unawaited(_loadPracticeFilter());
    }
  }

  @override
  void didUpdateWidget(covariant _CourseBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final languagesChanged =
        oldWidget.learningLanguageCode != widget.learningLanguageCode ||
            oldWidget.nativeLanguageCode != widget.nativeLanguageCode;
    final userChanged = oldWidget.userId != widget.userId;
    if (languagesChanged) {
      _lastPairKey = null;
    }
    if (widget.isCurrentTab &&
        (languagesChanged || userChanged || !oldWidget.isCurrentTab)) {
      if (languagesChanged || _features.isEmpty) {
        _isLoading = true;
      }
      _loadFeaturesIfNeeded(force: languagesChanged || !oldWidget.isCurrentTab);
      unawaited(_loadPracticeProgress());
      if (languagesChanged || userChanged || !oldWidget.isCurrentTab) {
        unawaited(_loadPracticeFilter());
      }
    }
  }

  @override
  void dispose() {
    GrammarCatalogService.courseModelChanged
        .removeListener(_onCourseModelChanged);
    _removeTutorialOverlay();
    super.dispose();
  }

  /// The course moved to another model (onboarded "latest"): reload it.
  void _onCourseModelChanged() {
    if (widget.isCurrentTab) _loadFeaturesIfNeeded(force: true);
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
        _selectedCefr = null;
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
      final catalog = await GrammarCatalogService.getCatalog(
        learningLanguageCode: learningCode,
        nativeLanguageCode: nativeCode,
      );
      if (!mounted) return;
      setState(() {
        _features = catalog.features;
        _selectedCefr = courseCurrentCefr(
          buildCourseCefrLevels(
            catalog.features,
            completedPracticeKeys: _completedPracticeKeys,
          ),
        );
      });
      unawaited(maybeOfferLatestCourseModel(
        context,
        catalog: catalog,
        userId: widget.userId,
        learningLanguageCode: learningCode,
        nativeLanguageCode: nativeCode,
      ));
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
        return f.copyWith(
          articleRead: u.articleRead,
          articleFavorite: u.articleFavorite,
        );
      }).toList();
      _followCurrentLevelIfSelectedCompleted();
    });
  }

  void _followCurrentLevelIfSelectedCompleted() {
    final levels = buildCourseCefrLevels(
      _features,
      completedPracticeKeys: _completedPracticeKeys,
    );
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
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final featureId = feature.id;
    setState(() => _selectedFeatureId = featureId);
    final display = await loadGrammarArticleDisplay(
      grammarCatalogId: featureId,
      nativeLanguageCode: nativeCode,
      learningLanguageCode: widget.learningLanguageCode,
      feature: feature,
    );
    if (!mounted) return;
    setState(() {
      _openArticle = display;
      _openArticlePaged = true;
      _openArticleQuizOnly = false;
      _openPracticeKey = null;
    });
  }

  Future<void> _loadPracticeProgress() async {
    final keys = await CoursePracticeProgressStore.load(
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
    );
    if (!mounted) return;
    setState(() => _completedPracticeKeys = keys);
  }

  Future<void> _loadPracticeFilter() async {
    final filter = await _filterStore.load(
      userId: widget.userId,
      learningLanguageCode: widget.learningLanguageCode,
      nativeLanguageCode: widget.nativeLanguageCode,
    );
    if (!mounted) return;
    setState(() => _practiceFilter = filter);
  }

  Future<void> _savePracticeFilter(CoursePracticeFilter filter) async {
    setState(() => _practiceFilter = filter);
    final userId = widget.userId;
    final learning = widget.learningLanguageCode?.trim() ?? '';
    final native = widget.nativeLanguageCode?.trim() ?? '';
    if (userId == null || learning.isEmpty || native.isEmpty) return;
    await _filterStore.save(
      userId: userId,
      learningLanguageCode: learning,
      nativeLanguageCode: native,
      filter: filter,
    );
  }

  void _openPracticeFilter() {
    unawaited(
      showCoursePracticeFilterSheet(
        context: context,
        readArticles: coursePracticeReadArticles(_features),
        filter: _practiceFilter,
        onChanged: (next) => unawaited(_savePracticeFilter(next)),
      ),
    );
  }

  Future<void> _completePractice(String key) async {
    final next = {..._completedPracticeKeys, key};
    setState(() => _completedPracticeKeys = next);
    final learning = widget.learningLanguageCode?.trim() ?? '';
    final native = widget.nativeLanguageCode?.trim() ?? '';
    if (learning.isEmpty || native.isEmpty) return;
    await CoursePracticeProgressStore.save(
      learningLanguageCode: learning,
      nativeLanguageCode: native,
      keys: next,
    );
  }

  Future<void> _startHubAction({
    required String action,
    required Future<void> Function() run,
  }) async {
    final token = ++_startHubToken;
    final spinnerDelay = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || token != _startHubToken) return;
      setState(() => _startingHub = action);
    });
    try {
      await run();
    } finally {
      spinnerDelay.cancel();
      if (mounted && token == _startHubToken) {
        setState(() => _startingHub = null);
      }
    }
  }

  Future<void> _continueNextStep(CourseNextPathAction action) {
    return _startHubAction(
      action: 'continue',
      run: () async {
        if (action.isPractice) {
          final step = action.practiceStep;
          if (step != null) await _openPractice(step);
          return;
        }
        final feature = action.feature;
        if (feature != null) await _openFeature(feature);
      },
    );
  }

  Future<void> _openCoursePractice() async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final l10n = AppLocalizations.of(context)!;
    try {
      final session = await GrammarCatalogService.startCoursePracticeSession(
        grammarCatalogIds: coursePracticeIncludedIds(
          _practiceFilter,
          _features,
        ),
      );
      if (!mounted) return;
      if (session.isReady) {
        final title = l10n.courseCategoryPractice;
        final cefr = courseCurrentCefr(
              buildCourseCefrLevels(
                _features,
                completedPracticeKeys: _completedPracticeKeys,
              ),
            ) ??
            '';
        setState(() {
          _openPracticeKey = null;
          _openArticlePaged = true;
          _openArticleQuizOnly = true;
          _openArticle = GrammarArticleDisplay(
            article: GrammarArticle(
              id: 0,
              title: title,
              description: '',
              text: '',
              quiz: GrammarArticleQuiz(questions: session.questions),
            ),
            feature: GrammarCatalogFeature(
              id: 0,
              name: 'practice.course',
              articleTitle: title,
              articleDescription: '',
              cefr: cefr,
              lemmaCount: 0,
            ),
          );
        });
        return;
      }
      if (session.isExhausted) {
        AppSnackbar.showNeutral(context, l10n.coursePracticeEmpty);
        return;
      }
      AppSnackbar.showNeutral(context, l10n.grammarArticlePracticeGenerating);
    } on AuthenticationException {
      if (!mounted) return;
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
    } on ApiException catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.showError(context, l10n.offlineReconnectAndRetry);
    }
  }

  Future<void> _openPractice(CourseCategoryStep step) async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final l10n = AppLocalizations.of(context)!;
    final questions = await loadCoursePracticeQuestions(
      features: step.items,
      nativeLanguageCode: nativeCode,
    );
    if (!mounted) return;
    if (questions.isEmpty) {
      AppSnackbar.showNeutral(context, l10n.coursePracticeEmpty);
      return;
    }
    final sampled = sampleGrammarArticleQuizQuestions(
      questions,
      maxCount: kCoursePracticeQuizSampleSize,
    );
    final title = l10n.courseCategoryPractice;
    final cefr = step.items.isEmpty ? '' : step.items.first.cefr;
    setState(() {
      _openPracticeKey = step.categoryKey;
      _openArticlePaged = true;
      _openArticleQuizOnly = true;
      _openArticle = GrammarArticleDisplay(
        article: GrammarArticle(
          id: 0,
          title: title,
          description: '',
          text: '',
          quiz: GrammarArticleQuiz(questions: sampled),
        ),
        feature: GrammarCatalogFeature(
          id: 0,
          name: 'practice.review',
          articleTitle: title,
          articleDescription: '',
          cefr: cefr,
          lemmaCount: 0,
        ),
      );
    });
  }

  /// Favorites use the same overlay as step lessons, with the full article.
  Future<void> _openFavorite(GrammarCatalogFeature feature) async {
    final nativeCode = widget.nativeLanguageCode?.trim();
    if (nativeCode == null || nativeCode.isEmpty || !widget.isOnline) return;
    final featureId = feature.id;
    setState(() => _selectedFeatureId = featureId);
    final display = await loadGrammarArticleDisplay(
      grammarCatalogId: featureId,
      nativeLanguageCode: nativeCode,
      learningLanguageCode: widget.learningLanguageCode,
      feature: feature,
    );
    if (!mounted) return;
    setState(() {
      _openArticle = display;
      _openArticlePaged = false;
      _openArticleQuizOnly = false;
      _openPracticeKey = null;
    });
  }

  void _onLockedTap(BuildContext tapContext, {required bool placeholder}) {
    final l10n = AppLocalizations.of(context)!;
    AppSnackbar.showNeutralAt(
      tapContext,
      message:
          placeholder ? l10n.grammarArticleScheduledNotice : l10n.courseLocked,
      preferBelow: true,
    );
  }

  String? _learningLanguageName(BuildContext context) {
    final code = widget.learningLanguageCode?.trim().toLowerCase();
    if (code == null || code.isEmpty) return null;
    final languages = context.watch<LanguagesProvider>().languages;
    Language? match;
    for (final language in languages) {
      if (language.code == code) {
        match = language;
        break;
      }
    }
    if (match == null) return code;
    return getLanguageDisplayName(context, match);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final usingPlaceholder = !_isLoading && _features.isEmpty && _error == null;
    final pathFeatures =
        usingPlaceholder ? buildPlaceholderCourseFeatures() : _features;
    final levels = buildCourseCefrLevels(
      pathFeatures,
      completedPracticeKeys: _completedPracticeKeys,
    );
    final currentCefr = courseCurrentCefr(levels);
    final requestedCefr = _selectedCefr ?? currentCefr;
    final selectedCefr =
        requestedCefr != null && courseCefrLevelUnlocked(requestedCefr, levels)
            ? requestedCefr
            : currentCefr;
    final favs = favoriteGrammarCatalogFeaturesInGroupOrder(
      _features,
      GrammarCatalogGroupBy.cefr,
    );
    final includedIds = coursePracticeIncludedIds(_practiceFilter, _features);
    final readArticles = coursePracticeReadArticles(_features);
    final canPractice = includedIds.isNotEmpty;
    final showHubCards = usingPlaceholder || _features.isNotEmpty;
    final practiceUnlocked = courseHubPracticeUnlocked(_completedPracticeKeys);
    final filterActive = coursePracticeFilterIsModified(
      _practiceFilter,
      readArticles: readArticles,
    );
    final nextAction = courseNextPathAction(levels);

    final openArticle = _openArticle;
    final sessionPracticeKey = _openArticleQuizOnly ? _openPracticeKey : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        AppRefreshIndicator(
          onRefresh: () => _loadFeaturesIfNeeded(force: true),
          child: ListView(
            key: const ValueKey<String>('course-path-list'),
            controller: widget.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              HubGreeting(
                languageCode: widget.learningLanguageCode?.trim().toLowerCase(),
                subtitle: courseHubIntroSubtitle(
                  l10n,
                  _learningLanguageName(context),
                ),
                trailing: TipsBadgeButton(
                  onPressed: _startCourseTutorial,
                  tooltip: l10n.courseHowToUseCourse,
                ),
              ),
              const SizedBox(height: 16),
              if (_features.isEmpty && (_isLoading || _error != null))
                const CourseLoadingPlaceholder()
              else ...[
                if (showHubCards && nextAction != null) ...[
                  RepaintBoundary(
                    key: _tutorialNextKey,
                    child: CourseNextStepCard(
                      action: nextAction,
                      isStarting: _startingHub == 'continue',
                      favorites: favs,
                      selectedFeatureId: _selectedFeatureId,
                      catalogTutorialKey: _tutorialCatalogKey,
                      favoritesTutorialKey: _tutorialFavoritesKey,
                      onOpenCatalog: () =>
                          unawaited(GuideScreen.openAsRoute(context)),
                      onOpenFavorite: _openFavorite,
                      onContinue: usingPlaceholder ||
                              !widget.isOnline ||
                              nextAction.isComplete
                          ? null
                          : () => unawaited(_continueNextStep(nextAction)),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (showHubCards) ...[
                  RepaintBoundary(
                    key: _tutorialPracticeKey,
                    child: CourseHubActions(
                      articleCount: includedIds.length,
                      onPractice: usingPlaceholder ||
                              !widget.isOnline ||
                              !canPractice ||
                              !practiceUnlocked
                          ? null
                          : () => unawaited(
                                _startHubAction(
                                  action: 'practice',
                                  run: _openCoursePractice,
                                ),
                              ),
                      onFilter: usingPlaceholder ? null : _openPracticeFilter,
                      isPracticeStarting: _startingHub == 'practice',
                      filterActive: filterActive,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (usingPlaceholder || _features.isNotEmpty) ...[
                  CoursePathSubtitle(label: l10n.coursePathTitle),
                  RepaintBoundary(
                    key: _tutorialPathKey,
                    child: CourseCefrPathCard(
                      levels: levels,
                      selectedCefr: selectedCefr,
                      currentCefr: currentCefr,
                      selectedFeatureId: _selectedFeatureId,
                      tapNotice: usingPlaceholder
                          ? l10n.grammarArticleScheduledNotice
                          : null,
                      onSelectedCefr: (cefr) {
                        if (!courseCefrLevelUnlocked(cefr, levels)) return;
                        setState(() => _selectedCefr = cefr);
                      },
                      onOpenFeature: usingPlaceholder ? (_) {} : _openFeature,
                      onOpenPractice: usingPlaceholder ? (_) {} : _openPractice,
                      completedPracticeKeys: _completedPracticeKeys,
                      onLockedTap: (_, tapContext) => _onLockedTap(
                        tapContext,
                        placeholder: usingPlaceholder,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        if (openArticle != null)
          GrammarArticleScreen(
            key: ValueKey<String>(
              'course-article-'
              '${_openPracticeKey ?? openArticle.feature?.id ?? openArticle.article.id}-'
              '${_openArticleQuizOnly ? 'quiz' : 'article'}',
            ),
            article: openArticle.article,
            feature: openArticle.feature,
            taggedLemmas: openArticle.taggedLemmas,
            learningLanguageCode: widget.learningLanguageCode,
            nativeLanguageCode: widget.nativeLanguageCode,
            paged: _openArticlePaged,
            quizOnly: _openArticleQuizOnly,
            quizSampleCount: _openArticleQuizOnly
                ? openArticle.article.quiz.questions.length
                : null,
            onDismiss: () => setState(() {
              _openArticle = null;
              _openArticlePaged = true;
              _openArticleQuizOnly = false;
              _openPracticeKey = null;
            }),
            onReadChanged: (read) {
              // Path practice is a quiz-only overlay with a synthetic feature.
              // Finishing a real article must not complete the following
              // practice node, even if a practice key is still in memory.
              final pathPractice = sessionPracticeKey != null &&
                  (openArticle.feature?.id ?? 0) <= 0;
              if (pathPractice && read) {
                unawaited(_completePractice(sessionPracticeKey));
                return;
              }
              final featureId =
                  openArticle.feature?.id ?? openArticle.article.id;
              if (featureId > 0) {
                _patchFeatureRead(featureId, read);
              }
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
