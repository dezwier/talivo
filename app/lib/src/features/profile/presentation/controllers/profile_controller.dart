import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_filter_state.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

class ProfileController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;
  final LanguagesProvider _languagesProvider;

  // Statistics state
  SummaryStats? _summaryStats;
  LeitnerDistribution? _leitnerDistribution;
  PracticeDaily? _practiceDaily;
  String _practiceMetricType = 'exercises';
  bool _isCumulative = false;
  bool _isRefreshingStats = false;
  String? _statsError;

  // Filter state
  final ProfileFilterState _filterState = ProfileFilterState();
  List<Topic> _topics = [];
  bool _isLoadingTopics = false;

  // Languages
  List<Language> _languages = [];

  // Image picker
  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadingImage = false;

  // Track previous user ID to detect login
  int? _previousUserId;

  ProfileController(
    this._authProvider,
    this._topicsProvider,
    this._languagesProvider,
  ) {
    // Initialize previous user ID
    _previousUserId = _authProvider.currentUser?.id;
    // Listen to provider changes
    _authProvider.addListener(_onAuthChanged);
    _topicsProvider.addListener(_onTopicsChanged);
    _languagesProvider.addListener(_onLanguagesChanged);

    // Load initial data
    _loadLanguages(_languagesProvider);
    _loadTopics(_topicsProvider);

    // Load statistics if user is already logged in
    if (_authProvider.isLoggedIn) {
      loadStatistics();
    }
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
  String get practiceMetricType => _practiceMetricType;
  bool get isCumulative => _isCumulative;
  bool get isRefreshingStats => _isRefreshingStats;
  String? get statsError => _statsError;
  ProfileFilterState get filterState => _filterState;
  List<Topic> get topics => _topics;
  bool get isLoadingTopics => _isLoadingTopics;
  List<Language> get languages => _languages;
  bool get isUploadingImage => _isUploadingImage;

  void _onAuthChanged() {
    // Track previous user ID to detect login
    final previousUserId = _previousUserId;
    final currentUser = _authProvider.currentUser;
    final currentUserId = currentUser?.id;
    
    if (_authProvider.isLoggedIn) {
      // If user changed (different user ID), reset filters to default
      if (previousUserId != currentUserId) {
        final maxBins = currentUser?.leitnerMaxBins ?? 7;
        _filterState.resetFiltersToDefault(maxBins);
      }
      
      // Load topics first, then wait for them to be available before loading statistics
      _loadTopics(_topicsProvider);
      
      // Wait for topics to load, then load statistics
      // This ensures all data is available when statistics are loaded
      Future.delayed(const Duration(milliseconds: 200), () async {
        if (!_authProvider.isLoggedIn) return;
        
        // Wait for topics to be loaded if they're still loading
        int retries = 0;
        while (_topicsProvider.isLoading && retries < 10 && _authProvider.isLoggedIn) {
          await Future.delayed(const Duration(milliseconds: 100));
          retries++;
        }
        
        // Reload topics to ensure we have the latest list
        _loadTopics(_topicsProvider);
        
        // Now load statistics with the correct topic list
        if (_authProvider.isLoggedIn) {
          loadStatistics();
        }
      });
    } else {
      // Clear statistics when logged out
      _summaryStats = null;
      _leitnerDistribution = null;
      _practiceDaily = null;
      notifyListeners();
    }
    
    // Update previous user ID for next change
    _previousUserId = currentUserId;
  }

  void _onTopicsChanged() {
    _loadTopics(_topicsProvider);
    // Reload statistics when topics change (e.g., after following/unfollowing a topic)
    // This ensures the profile cards reflect the updated topic list
    if (_authProvider.currentUser != null) {
      loadStatistics();
    }
  }

  void _onLanguagesChanged() {
    _loadLanguages(_languagesProvider);
  }

  void _loadTopics(TopicsProvider topicsProvider) {
    final wasEmpty = _filterState.selectedTopicIds.isEmpty;

    _isLoadingTopics = topicsProvider.isLoading;
    _topics = topicsProvider.topics;
    notifyListeners();

    // Set all topics as selected by default if nothing is selected
    // This ensures all topics are ON by default
    if (_topics.isNotEmpty && wasEmpty) {
      final topicIds = _topics.map((t) => t.id).toSet();
      _filterState.updateFilters(topicIds: topicIds);
      // Reload statistics after initializing topics
      if (_authProvider.currentUser != null) {
        loadStatistics();
      }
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

  Future<void> refreshProfile() async {
    // Refresh user data from API if logged in
    if (_authProvider.currentUser != null) {
      try {
        // Use update-languages endpoint to get fresh user data (it returns full user object)
        await _authProvider.updateUserLanguages(
          null, // Don't change native language
          null, // Don't change learning language
        );
      } catch (e) {
        // If refresh fails, just continue
      }
    }

    _loadTopics(_topicsProvider);
    await loadStatistics(isRefresh: true);
  }

  Future<void> loadStatistics({bool isRefresh = false}) async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return;

    if (isRefresh) {
      _isRefreshingStats = true;
    }
    _statsError = null;
    notifyListeners();

    try {
      // Load summary stats - always show everything (no filters, use defaults)
      final summaryResult = await StatisticsService.getLanguageSummaryStats(
        userId: currentUser.id,
      );

      // Load Leitner distribution for learning language - keep filters for bins
      LeitnerDistribution? leitnerDist;
      if (currentUser.langLearning != null && currentUser.langLearning!.isNotEmpty) {
        final maxBins = currentUser.leitnerMaxBins;
        final leitnerResult = await StatisticsService.getLeitnerDistribution(
          userId: currentUser.id,
          languageCode: currentUser.langLearning!,
          includeLemmas: _filterState.includeLemmas,
          includePhrases: _filterState.includePhrases,
          topicIds: _filterState.topicIdsParam,
          includeWithoutTopic: _filterState.showLemmasWithoutTopic,
          levels: _filterState.levelsParam,
          partOfSpeech: _filterState.partOfSpeechParam,
          hasImages: _filterState.hasImagesParam,
          hasAudio: _filterState.hasAudioParam,
          isComplete: _filterState.isCompleteParam,
          leitnerBins: _filterState.getLeitnerBinsParam(maxBins),
          learningStatus: _filterState.getLearningStatusParam(),
        );

        if (leitnerResult['success'] == true) {
          leitnerDist = leitnerResult['data'] as LeitnerDistribution;
        }
      }

      // Load practice daily data - always show everything (no filters, use defaults)
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: currentUser.id,
        metricType: _practiceMetricType,
        cumulative: _isCumulative,
      );

      PracticeDaily? practiceDaily;
      if (practiceDailyResult['success'] == true) {
        practiceDaily = practiceDailyResult['data'] as PracticeDaily;
      }

      if (summaryResult['success'] == true) {
        _summaryStats = summaryResult['data'] as SummaryStats;
        _statsError = null; // Clear any previous errors
      } else {
        final errorMessage = summaryResult['message'] as String? ?? 'Failed to load statistics';
        _statsError = errorMessage;
        
        // Only log out on authentication errors if this is not the initial load
        // (to avoid logging out immediately after login due to timing issues)
        // Don't auto-logout on first load to avoid race conditions
        if (isRefresh && 
            (errorMessage.contains('Authentication required') || 
             errorMessage.contains('Invalid authentication'))) {
          // Token might be invalid - check if token exists
          final hasToken = await TokenStorage.hasToken();
          if (!hasToken && _authProvider.isLoggedIn) {
            // No token but user is logged in - clear session
            await _authProvider.logout();
          }
        }
      }
      _leitnerDistribution = leitnerDist;
      _practiceDaily = practiceDaily;
      _isRefreshingStats = false;
      notifyListeners();
    } catch (e) {
      _statsError = 'Error loading statistics: ${e.toString()}';
      _isRefreshingStats = false;
      notifyListeners();
    }
  }

  Future<void> loadPracticeDaily() async {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) return;

    try {
      // Load only practice daily data - always show everything (no filters, use defaults)
      final practiceDailyResult = await StatisticsService.getPracticeDaily(
        userId: currentUser.id,
        metricType: _practiceMetricType,
        cumulative: _isCumulative,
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

  void setPracticeMetricType(String newMetricType) {
    _practiceMetricType = newMetricType;
    notifyListeners();
    loadPracticeDaily();
  }

  void setCumulative(bool cumulative) {
    _isCumulative = cumulative;
    notifyListeners();
    loadPracticeDaily();
  }

  /// Pick image from gallery and upload
  /// Returns a map with 'success' and 'message' keys
  Future<Map<String, dynamic>> pickProfileImage() async {
    if (_authProvider.currentUser == null || _isUploadingImage) {
      return {'success': false, 'message': 'Cannot upload image'};
    }

    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image == null) {
        // User cancelled
        return {'success': false, 'message': 'User cancelled'};
      }

      _isUploadingImage = true;
      notifyListeners();

      final result = await _authProvider.uploadProfileImage(File(image.path));

      _isUploadingImage = false;
      notifyListeners();

      return result;
    } catch (e) {
      _isUploadingImage = false;
      notifyListeners();
      return {'success': false, 'message': 'Failed to pick image: ${e.toString()}'};
    }
  }
}

