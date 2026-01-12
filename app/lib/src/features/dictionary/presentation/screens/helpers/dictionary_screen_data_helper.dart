import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

/// Helper class for data loading functionality in DictionaryScreen
class DictionaryScreenDataHelper {
  final DictionaryController controller;
  final LanguageVisibilityManager languageVisibilityManager;
  final TopicsProvider topicsProvider;
  final LanguagesProvider languagesProvider;
  final Function(List<Language>) setAllLanguages;
  final Function(List<Topic>) setAllTopics;
  final Function(bool) setIsLoadingTopics;
  final Function() onControllerChanged;
  final VoidCallback setState;

  DictionaryScreenDataHelper({
    required this.controller,
    required this.languageVisibilityManager,
    required this.topicsProvider,
    required this.languagesProvider,
    required this.setAllLanguages,
    required this.setAllTopics,
    required this.setIsLoadingTopics,
    required this.onControllerChanged,
    required this.setState,
  });

  void loadLanguages() {
    final languages = languagesProvider.languages;
    
    // Don't initialize here - wait for handleControllerChanged() when user data is available
    // This ensures we initialize with the correct native/learning languages
    // Only initialize for logged out user if we're definitely logged out and haven't initialized
    if (controller.currentUser == null && languageVisibilityManager.shouldInitializeOnStartup()) {
      // Only initialize for logged out user if we're sure there's no user data coming
      // Check if auth provider has finished initializing
      languageVisibilityManager.initializeForLoggedOutUser(languages);
    }
    
    // Defer all state updates to avoid calling setState() during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setAllLanguages(languages);
      
      // Update defaults based on user state
      onControllerChanged();
      
      // Set language filter after visibility is initialized (for search only)
      // Only set if languages to show have changed to avoid infinite loops
      final visibleCodes = languageVisibilityManager.getVisibleLanguageCodes();
      if (languageVisibilityManager.languagesToShow.isNotEmpty) {
        // Check if values actually changed before setting to avoid triggering reloads
        final currentVisible = controller.visibleLanguageCodes.toSet();
        final newVisible = visibleCodes.toSet();
        if (currentVisible != newVisible) {
          controller.setVisibleLanguageCodes(visibleCodes);
        }
        final currentLanguageCodes = controller.languageCodes.toSet();
        if (currentLanguageCodes != newVisible) {
          controller.setLanguageCodes(visibleCodes);
        }
      }
      
      setState();
    });
  }
  
  void loadTopics() {
    // Always get fresh data from provider (don't capture stale values)
    final topics = topicsProvider.topics;
    final isLoading = topicsProvider.isLoading;
    
    // Defer all state updates to avoid calling setState() during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setIsLoadingTopics(isLoading);
      setAllTopics(topics);
      
      // Set all available topic IDs in controller first (this doesn't trigger reload)
      final topicIds = topics.map((t) => t.id).toSet();
      controller.setAllAvailableTopicIds(topicIds);
      
      // Remove any selected topic IDs that are no longer available (e.g., private topics after logout)
      final validSelectedIds = controller.selectedTopicIds.intersection(topicIds);
      if (validSelectedIds.length != controller.selectedTopicIds.length) {
        // Some selected topics are no longer available, update the filter
        if (validSelectedIds.isEmpty && topics.isNotEmpty) {
          // If all selected topics were removed, select all available topics
          controller.setTopicFilter(topicIds);
        } else {
          // Keep only the valid selected topics
          controller.setTopicFilter(validSelectedIds);
        }
      }
      // Note: We don't auto-select all topics if selectedTopicIds is empty
      // This allows the filter to work correctly - empty means "no filter" (show all)
      // The filter sheet will default to all topics when opened, but we preserve
      // the user's explicit selection (including empty = show all)
      
      setState();
    });
  }

  void handleControllerChanged(List<Language> allLanguages, [bool needsResetOnLogin = false]) {
    // Update language visibility defaults when user data is loaded
    // Only initialize on app startup - don't override user's visibility selection
    if (controller.currentUser != null && allLanguages.isNotEmpty) {
      final sourceCode = controller.sourceLanguageCode;
      final targetCode = controller.targetLanguageCode;
      
      // Always initialize on app startup for logged in users with native/learning languages
      // This ensures both native and learning languages are visible by default
      // Allow re-initialization if we previously initialized for logged out user
      // Or if we need to reset on login (languages loaded after login)
      if (needsResetOnLogin || languageVisibilityManager.shouldInitializeOnStartup(allowReinitForLoggedIn: true)) {
        // Initialize even if only one language is available (but prefer both)
        if (sourceCode != null || targetCode != null) {
          languageVisibilityManager.initializeForLoggedInUser(
            allLanguages,
            sourceCode,
            targetCode,
            forceReset: needsResetOnLogin,
          );
          // Defer controller updates to avoid calling notifyListeners() during build
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // Set language filter to visible languages (for search only)
            // Only set if values have changed to avoid infinite loops
            final visibleCodes = languageVisibilityManager.getVisibleLanguageCodes();
            final currentVisible = controller.visibleLanguageCodes.toSet();
            final newVisible = visibleCodes.toSet();
            if (currentVisible != newVisible) {
              controller.setVisibleLanguageCodes(visibleCodes);
            }
            final currentLanguageCodes = controller.languageCodes.toSet();
            if (currentLanguageCodes != newVisible) {
              controller.setLanguageCodes(visibleCodes);
            }
            setState();
          });
        }
      }
    } else if (controller.currentUser == null && allLanguages.isNotEmpty) {
      // When logged out, default to English only on app startup
      if (languageVisibilityManager.shouldInitializeOnStartup()) {
        languageVisibilityManager.initializeForLoggedOutUser(allLanguages);
        // Defer controller updates to avoid calling notifyListeners() during build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // Set language filter to visible languages (for search only)
          // Only set if values have changed to avoid infinite loops
          final visibleCodes = languageVisibilityManager.getVisibleLanguageCodes();
          final currentVisible = controller.visibleLanguageCodes.toSet();
          final newVisible = visibleCodes.toSet();
          if (currentVisible != newVisible) {
            controller.setVisibleLanguageCodes(visibleCodes);
          }
          final currentLanguageCodes = controller.languageCodes.toSet();
          if (currentLanguageCodes != newVisible) {
            controller.setLanguageCodes(visibleCodes);
          }
          setState();
        });
      }
    }
  }
}

