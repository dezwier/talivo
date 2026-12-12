import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/data/trophy_service.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/core/api/app_session.dart';

class ProfileController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;
  final LanguagesProvider _languagesProvider;

  /// When set, stats are only scheduled on topic change when this tab is current (avoids cascade when Topics tab refreshes).
  final ValueNotifier<bool>? _isCurrentTabNotifier;

  // Statistics state
  SummaryStats? _summaryStats;
  LeitnerDistribution? _leitnerDistribution;
  PracticeDaily? _practiceDaily;
  bool _isRefreshingStats = false;
  String? _statsError;

  // Filter state
  final ProfileFilter _filterState = ProfileFilter();
  List<Trophy> _trophies = [];
  bool _isLoadingTrophies = true;
  int? _lastTrophiesLoadedUserId;
  Future<void>? _trophiesInFlight;

  // Languages
  List<Language> _languages = [];

  // Detects login, another user and deleted data.
  (int, int)? _previousUserKey;

  // Coalesce stats loading to a single run (avoid duplicate loads on login/reopen)
  bool _isLoadingStatistics = false;
  bool _loadStatisticsScheduled = false;
  bool _hasStartedInitialLoad = false;
  bool _statisticsStale = false;

  /// When the last stats load completed; used to skip redundant schedule from _onTopicsChanged.
  DateTime? _lastStatisticsLoadCompletedAt;

  ProfileController(
    this._authProvider,
    this._topicsProvider,
    this._languagesProvider, [
    ValueNotifier<bool>? isCurrentTabNotifier,
  ]) : _isCurrentTabNotifier = isCurrentTabNotifier {
    _previousUserKey = _authProvider.userDataKey;
    // Listen to provider changes
    _authProvider.addListener(_onAuthChanged);
    _topicsProvider.addListener(_onTopicsChanged);
    _languagesProvider.addListener(_onLanguagesChanged);

    // Load initial data
    _loadLanguages(_languagesProvider);
    _syncFilterStateFromTopics();

    // Stats load is deferred until the profile tab is first shown (screen calls startInitialLoadIfNeeded).
  }

  /// Call when the profile tab becomes current for the first time to load statistics. Idempotent.
  void startInitialLoadIfNeeded() {
    if (_hasStartedInitialLoad) return;
    if (!_authProvider.isLoggedIn) return;
    _hasStartedInitialLoad = true;
    // Paint the last known profile at once; the fresh load replaces it in place.
    unawaited(_applyCachedProfile());
    _loadTrophies();
    _scheduleLoadStatistics();
  }

  static const _trophiesCacheName = 'profile_trophies';

  /// Fills stats and trophies from the device cache, without waiting for the
  /// scheduled load, so the page opens at its final size.
  Future<void> _applyCachedProfile() async {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return;
    var changed = false;
    try {
      final cached = await ApiResponseCache.instance.get('profile', userId);
      final map = cached == null ? null : jsonDecode(cached);
      if (map is Map<String, dynamic> &&
          _authProvider.currentUser?.id == userId) {
        if (_summaryStats == null && map['summary_stats'] != null) {
          _summaryStats = SummaryStats.fromJson(
              map['summary_stats'] as Map<String, dynamic>);
          changed = true;
        }
        if (_practiceDaily == null && map['practice_daily'] != null) {
          _practiceDaily = PracticeDaily.fromJson(
              map['practice_daily'] as Map<String, dynamic>);
          changed = true;
        }
      }
    } catch (_) {}
    try {
      final cached =
          await ApiResponseCache.instance.get(_trophiesCacheName, userId);
      final list = cached == null ? null : jsonDecode(cached);
      if (list is List &&
          _isLoadingTrophies &&
          _authProvider.currentUser?.id == userId) {
        _trophies = list
            .map((e) => Trophy.fromJson(e as Map<String, dynamic>))
            .toList();
        _isLoadingTrophies = false;
        changed = true;
      }
    } catch (_) {}
    if (changed) notifyListeners();
  }

  /// Lesson finished while Profile was in the background. Reload on next visit.
  void markStatisticsStale() {
    _statisticsStale = true;
  }

  /// Reload summary/calendar if a lesson completed while this tab was hidden.
  void reloadStatisticsIfStale() {
    if (!_statisticsStale) return;
    if (!_authProvider.isLoggedIn) return;
    _statisticsStale = false;
    _hasStartedInitialLoad = true;
    loadStatistics(isRefresh: true, loadLeitner: false);
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _topicsProvider.removeListener(_onTopicsChanged);
    _languagesProvider.removeListener(_onLanguagesChanged);
    super.dispose();
  }

  // Getters
  SummaryStats? get summaryStats => _summaryStats;
  LeitnerDistribution? get leitnerDistribution => _leitnerDistribution;
  PracticeDaily? get practiceDaily => _practiceDaily;
  bool get isRefreshingStats => _isRefreshingStats;
  String? get statsError => _statsError;
  ProfileFilter get filterState => _filterState;
  List<Trophy> get trophies => _trophies;
  bool get isLoadingTrophies => _isLoadingTrophies;

  /// No stats load has finished yet for this user (the calendar pulses).
  bool get isAwaitingStatistics =>
      _lastStatisticsLoadCompletedAt == null && _statsError == null;
  List<Language> get languages => _languages;

  void _onAuthChanged() {
    final previousUserKey = _previousUserKey;
    final currentUserKey = _authProvider.userDataKey;

    if (_authProvider.isLoggedIn) {
      // Another user or deleted data: reset filters and stats.
      if (previousUserKey != currentUserKey) {
        const maxBins =
            20; // Effective max for filter UI (Fibonacci has no cap)
        _filterState.resetFiltersToDefault(maxBins);
        _summaryStats = null;
        _practiceDaily = null;
        _trophies = [];
        _lastTrophiesLoadedUserId = null;
        _isLoadingTrophies = true;
        _hasStartedInitialLoad = false;
        _lastStatisticsLoadCompletedAt = null;
      }

      _syncFilterStateFromTopics();
    } else {
      // Clear statistics when logged out
      _summaryStats = null;
      _leitnerDistribution = null;
      _practiceDaily = null;
      _trophies = [];
      _lastTrophiesLoadedUserId = null;
      _isLoadingTrophies = false;
      _hasStartedInitialLoad = false;
      notifyListeners();
    }

    _previousUserKey = currentUserKey;
  }

  /// Schedules one stats load after a short delay.
  /// Summary and practice daily load immediately (no topic dependency); Leitner waits for topics inside loadStatistics.
  /// Prevents duplicate loads on login/reopen/topics change.
  void _scheduleLoadStatistics() {
    if (_loadStatisticsScheduled || _isLoadingStatistics) return;
    if (!_authProvider.isLoggedIn) return;
    // Skip if we completed a load very recently (e.g. topics finished after first callback)
    if (_lastStatisticsLoadCompletedAt != null &&
        DateTime.now().difference(_lastStatisticsLoadCompletedAt!) <
            const Duration(seconds: 2)) {
      return;
    }
    _loadStatisticsScheduled = true;

    // Delay so the profile view can paint first after login (avoids flashy transition).
    Future.delayed(const Duration(milliseconds: 350), () async {
      _loadStatisticsScheduled = false;
      if (_authProvider.isLoggedIn) {
        loadStatistics();
      }
    });
  }

  void _onTopicsChanged() {
    _syncFilterStateFromTopics();
    // Only schedule stats when Profile tab is current (avoids summary/leitner/exercises-daily when user refreshed Topics tab)
    if (_isCurrentTabNotifier != null && !_isCurrentTabNotifier!.value) return;
    if (_authProvider.currentUser != null) {
      _scheduleLoadStatistics();
    }
  }

  void _onLanguagesChanged() {
    _loadLanguages(_languagesProvider);
  }

  void _syncFilterStateFromTopics() {
    final wasEmpty = _filterState.selectedTopicIds.isEmpty;
    final providerTopics = _topicsProvider.topics;
    if (providerTopics.isNotEmpty && wasEmpty) {
      final topicIds = providerTopics.map((t) => t.id).toSet();
      _filterState.updateFilters(topicIds: topicIds);
      notifyListeners();
    }
  }

  Future<void> _loadTrophies({bool force = false}) async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return;
    if (!force && _lastTrophiesLoadedUserId == currentUser.id) return;
    if (_trophiesInFlight != null) {
      await _trophiesInFlight;
      return;
    }
    final completer = Completer<void>();
    _trophiesInFlight = completer.future;
    // Keep showing trophies already on screen (cache or last load) while refreshing.
    if (_trophies.isEmpty) {
      _isLoadingTrophies = true;
      notifyListeners();
    }
    try {
      _trophies = await TrophyService.getMyTrophies();
      _lastTrophiesLoadedUserId = currentUser.id;
      unawaited(ApiResponseCache.instance.set(
        _trophiesCacheName,
        currentUser.id,
        jsonEncode([for (final t in _trophies) t.toJson()]),
      ));
    } catch (_) {
      if (_lastTrophiesLoadedUserId != currentUser.id) _trophies = [];
    } finally {
      completer.complete();
      _trophiesInFlight = null;
      _isLoadingTrophies = false;
      notifyListeners();
    }
  }

  void _loadLanguages(LanguagesProvider languagesProvider) {
    _languages = languagesProvider.languages;
    notifyListeners();
  }

  /// Extract available bins from Leitner distribution
  List<int> getAvailableBins() {
    if (_leitnerDistribution == null) return [];
    // Get bins that have count > 0
    return _leitnerDistribution!.distribution
        .where((binData) => binData.count > 0)
        .map((binData) => binData.bin)
        .toList()
      ..sort();
  }

  /// Refresh only what the profile tab shows: summary stats, trophies, and practice daily.
  /// User data (updateUserLanguages) and topics are not needed here; Leitner is shown on the learn page.
  Future<void> refreshProfile() async {
    await loadStatistics(isRefresh: true, loadLeitner: false);
    await _loadTrophies(force: true);
  }

  /// Delete lemma progress for [languageCode] (this user only), then refresh stats.
  Future<Map<String, dynamic>> deleteLanguageProgress(
      String languageCode) async {
    final result = await StatisticsService.deleteLanguageProgress(languageCode);
    if (result['success'] == true) {
      await loadStatistics(isRefresh: true, loadLeitner: false);
    }
    return result;
  }

  Future<void> loadStatistics(
      {bool isRefresh = false, bool loadLeitner = true}) async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return;
    // Prevent duplicate concurrent loads (allow explicit refresh)
    if (_isLoadingStatistics && !isRefresh) return;

    if (!isRefresh) {
      final cached =
          await ApiResponseCache.instance.get('profile', currentUser.id);
      if (cached != null) {
        try {
          final map = jsonDecode(cached) as Map<String, dynamic>?;
          if (map != null) {
            if (map['summary_stats'] != null) {
              _summaryStats = SummaryStats.fromJson(
                  map['summary_stats'] as Map<String, dynamic>);
            }
            if (map['practice_daily'] != null) {
              _practiceDaily = PracticeDaily.fromJson(
                  map['practice_daily'] as Map<String, dynamic>);
            }
            _statsError = null;
            _isLoadingStatistics = false;
            notifyListeners();
            _fetchProfileStatsAndReplace(currentUser.id,
                loadLeitner: loadLeitner);
            return;
          }
        } catch (_) {
          // Ignore cache parse errors; fall through to API load
        }
      }
    }

    _isLoadingStatistics = true;
    if (isRefresh) {
      _isRefreshingStats = true;
    }
    _statsError = null;
    // On initial load (!isRefresh) notify only at the end to avoid multiple UI flashes after login.
    if (isRefresh) notifyListeners();

    try {
      // Step 1: Summary first so the summary section paints immediately
      final summaryResult = await StatisticsService.getLanguageSummaryStats(
        userId: currentUser.id,
      );
      if (summaryResult['success'] == true) {
        _summaryStats = summaryResult['data'] as SummaryStats;
        _statsError = null;
      } else {
        _statsError =
            summaryResult['message'] as String? ?? 'Failed to load statistics';
        if (isRefresh &&
            (_statsError!.contains('Authentication required') ||
                _statsError!.contains('Invalid authentication'))) {
          final hasToken = await sessionStore.hasToken();
          if (!hasToken && _authProvider.isLoggedIn) {
            await _authProvider.logout();
          }
        }
      }
      if (isRefresh) notifyListeners();

      // Step 2: Time/day (practice daily); calendar uses same data, no separate API
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: currentUser.id,
      );
      PracticeDaily? practiceDaily;
      if (practiceDailyResult['success'] == true) {
        practiceDaily = practiceDailyResult['data'] as PracticeDaily;
      }
      _practiceDaily = practiceDaily;
      if (isRefresh) notifyListeners();

      // Step 3: Leitner distribution (filter-dependent) – used on learn page, skip for profile refresh.
      // Wait for topics only when loading Leitner, so summary chart can paint without delay.
      if (loadLeitner &&
          currentUser.langLearning != null &&
          currentUser.langLearning!.isNotEmpty) {
        await _topicsProvider.whenFirstLoadCompleted
            .timeout(const Duration(seconds: 3), onTimeout: () {});
        const maxBins = 20;
        final leitnerResult = await StatisticsService.getLeitnerDistribution(
          userId: currentUser.id,
          languageCode: currentUser.langLearning!,
          topicIds: _filterState.topicIdsParam,
          includeWithoutTopic: _filterState.showLemmasWithoutTopic,
          hasImages: _filterState.hasImagesParam,
          hasAudio: _filterState.hasAudioParam,
          isComplete: _filterState.isCompleteParam,
          leitnerBins: _filterState.getLeitnerBinsParam(maxBins),
          learningStatus: _filterState.getLearningStatusParam(),
        );
        if (leitnerResult['success'] == true) {
          _leitnerDistribution = leitnerResult['data'] as LeitnerDistribution;
        }
      }
      _isRefreshingStats = false;
      _isLoadingStatistics = false;
      _lastStatisticsLoadCompletedAt = DateTime.now();
      await _writeProfileCache(currentUser.id, _summaryStats, _practiceDaily);
      notifyListeners();
    } catch (e) {
      _statsError = 'Error loading statistics: ${e.toString()}';
      _isRefreshingStats = false;
      _isLoadingStatistics = false;
      _lastStatisticsLoadCompletedAt = DateTime.now();
      notifyListeners();
    }
  }

  Future<void> _fetchProfileStatsAndReplace(int userId,
      {bool loadLeitner = true}) async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null || currentUser.id != userId) return;
    try {
      final summaryResult = await StatisticsService.getLanguageSummaryStats(
        userId: currentUser.id,
      );
      if (summaryResult['success'] == true) {
        _summaryStats = summaryResult['data'] as SummaryStats;
        _statsError = null;
      }
      final practiceDailyResult =
          await StatisticsService.getPracticeDaily(userId: currentUser.id);
      if (practiceDailyResult['success'] == true) {
        _practiceDaily = practiceDailyResult['data'] as PracticeDaily;
      }
      if (loadLeitner &&
          currentUser.langLearning != null &&
          currentUser.langLearning!.isNotEmpty) {
        const maxBins = 20;
        final leitnerResult = await StatisticsService.getLeitnerDistribution(
          userId: currentUser.id,
          languageCode: currentUser.langLearning!,
          topicIds: _filterState.topicIdsParam,
          includeWithoutTopic: _filterState.showLemmasWithoutTopic,
          hasImages: _filterState.hasImagesParam,
          hasAudio: _filterState.hasAudioParam,
          isComplete: _filterState.isCompleteParam,
          leitnerBins: _filterState.getLeitnerBinsParam(maxBins),
          learningStatus: _filterState.getLearningStatusParam(),
        );
        if (leitnerResult['success'] == true) {
          _leitnerDistribution = leitnerResult['data'] as LeitnerDistribution;
        }
      }
      _lastStatisticsLoadCompletedAt = DateTime.now();
      await _writeProfileCache(currentUser.id, _summaryStats, _practiceDaily);
    } catch (_) {
      // Keep existing data
    }
    notifyListeners();
  }

  Future<void> _writeProfileCache(int userId, SummaryStats? summaryStats,
      PracticeDaily? practiceDaily) async {
    try {
      final payload = jsonEncode({
        if (summaryStats != null) 'summary_stats': summaryStats.toJson(),
        if (practiceDaily != null) 'practice_daily': practiceDaily.toJson(),
      });
      await ApiResponseCache.instance.set('profile', userId, payload);
    } catch (_) {}
  }

  Future<void> loadPracticeDaily() async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return;

    try {
      // Load only practice daily data - always show everything (no filters, use defaults)
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: currentUser.id,
      );

      PracticeDaily? practiceDaily;
      if (practiceDailyResult['success'] == true) {
        practiceDaily = practiceDailyResult['data'] as PracticeDaily;
      }

      _practiceDaily = practiceDaily;
      notifyListeners();
    } catch (e) {
      // Silently fail - don't show error for chart refresh
      // Keep existing data on error
    }
  }
}
