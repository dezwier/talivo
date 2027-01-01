import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_helper.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

/// Helper class for data loading functionality in DictionaryScreen
class DictionaryScreenDataHelper {
  final DictionaryController controller;
  final LanguageVisibilityHelper languageVisibilityManager;
  final TopicsProvider topicsProvider;
  final LanguagesProvider languagesProvider;
  final Function(List<Language>) setAllLanguages;
  final Function(List<Topic>) setAllTopics;
  final Function(bool) setIsLoadingTopics;
  final Function() onControllerChanged;
  final VoidCallback setState;
  final Future<void> Function()? onFiltersAutoAdjusted;

  /// A screen of one deck: its filter never takes in other decks.
  final bool singleTopic;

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
    this.singleTopic = false,
    this.onFiltersAutoAdjusted,
  });

  void loadLanguages() {
    final languages = languagesProvider.languages;

    // Don't initialize here - wait for handleControllerChanged() when user data is available
    // This ensures we initialize with the correct native/learning languages
    // Only initialize for logged out user if we're definitely logged out and haven't initialized
    if (controller.currentUser == null &&
        languageVisibilityManager.shouldInitializeOnStartup()) {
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

  /// The decks of the screen's kind: [TopicsProvider] holds those of Words and of Phrases.
  List<Topic> get _topics => topicsOfKind(topicsProvider.topics, controller.kind);

  /// Updates topic metadata without adjusting topic filters (used during language switch).
  void syncTopicsForLanguageSwitch() {
    final topics = _topics;
    setIsLoadingTopics(topicsProvider.isLoading);
    setAllTopics(topics);
    controller.setAllAvailableTopicIds(
      FilterSheetTopicOrder.visibleFilterTopicIds(
        topics,
        userId: controller.currentUser?.id,
      ),
    );
  }

  void loadTopics() {
    // Always get fresh data from provider (don't capture stale values)
    final topics = _topics;
    final isLoading = topicsProvider.isLoading;

    // Defer all state updates to avoid calling setState() during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setIsLoadingTopics(isLoading);
      setAllTopics(topics);

      final topicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
        topics,
        userId: controller.currentUser?.id,
      );
      final oldAvailable = controller.allAvailableTopicIds;
      controller.setAllAvailableTopicIds(topicIds);

      // Default to "all topics" when none selected yet (avoids first load showing only no-topic cards)
      if (controller.selectedTopicIds.isEmpty && topics.isNotEmpty) {
        controller.setTopicFilter(topicIds);
      } else if (oldAvailable != null &&
          oldAvailable.isNotEmpty &&
          controller.selectedTopicIds.length == oldAvailable.length &&
          controller.selectedTopicIds.containsAll(oldAvailable)) {
        // User had "all" selected (e.g. before login); expand to include new topics (e.g. private after login)
        controller.setTopicFilter(topicIds);
      } else {
        var adjusted = controller.absorbNewlyIntroducedTopicIds(
          topicIds,
          previouslyAvailable: oldAvailable,
          singleTopic: singleTopic,
        );
        final validSelectedIds =
            controller.selectedTopicIds.intersection(topicIds);
        if (validSelectedIds.length != controller.selectedTopicIds.length) {
          if (validSelectedIds.isEmpty && topics.isNotEmpty) {
            controller.setTopicFilter(topicIds);
          } else {
            controller.setTopicFilter(validSelectedIds);
          }
          adjusted = true;
        }
        if (adjusted) {
          final persist = onFiltersAutoAdjusted;
          if (persist != null) unawaited(persist());
        }
      }

      setState();
    });
  }

  void handleControllerChanged(List<Language> allLanguages,
      [bool needsResetOnLogin = false]) {
    // Update language visibility defaults when user data is loaded
    // Only initialize on app startup - don't override user's visibility selection
    if (controller.currentUser != null && allLanguages.isNotEmpty) {
      final sourceCode = controller.sourceLanguageCode;
      final targetCode = controller.targetLanguageCode;

      // Always initialize on app startup for logged in users with native/learning languages
      // This ensures both native and learning languages are visible by default
      // Allow re-initialization if we previously initialized for logged out user
      // Or if we need to reset on login (languages loaded after login)
      if (needsResetOnLogin ||
          languageVisibilityManager.shouldInitializeOnStartup(
              allowReinitForLoggedIn: true)) {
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
            final visibleCodes =
                languageVisibilityManager.getVisibleLanguageCodes();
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
          final visibleCodes =
              languageVisibilityManager.getVisibleLanguageCodes();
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

  /// Fetches full lemma rows for pinned recent cards missing from the list
  /// page; true when a card was refreshed.
  Future<bool> hydrateRecentlyTouchedLemmas(
    CardProcessingStore store, {
    required bool Function() isMounted,
  }) async {
    final ids = store.recentlyTouchedConceptIdsNewestFirst;
    // The kept list has its cards whole, and no server to ask.
    if (ids.isEmpty || controller.showsKeptList) return false;

    final serverById = {
      for (final item in controller.filteredItems) item.conceptId: item,
    };
    var changed = false;

    for (final conceptId in ids) {
      if (!isMounted()) break;
      if (!serverById.containsKey(conceptId)) continue;
      final server = serverById[conceptId];
      if (server != null && server.cards.isNotEmpty) {
        store.setLemmaPayload(conceptId, server);
        continue;
      }
      final cached = store.lemmaPayloadFor(conceptId);
      if (cached != null && cached.cards.isNotEmpty) {
        continue;
      }

      final refreshed = await controller.refreshConceptItem(
        conceptId,
        stableChrome: store.chromeFor(conceptId),
      );
      if (!isMounted()) break;
      if (!refreshed) continue;
      changed = true;
      for (final item in controller.filteredItems) {
        if (item.conceptId == conceptId) {
          store.setLemmaPayload(conceptId, item);
          break;
        }
      }
    }

    return changed;
  }

  /// What of the topic filter goes into the list request.
  String topicFilterSignature() {
    List<int> sorted(Iterable<int>? ids) => [...?ids]..sort();
    final forApi = controller.getTopicIdsForApi();
    return [
      forApi == null ? '-' : sorted(forApi).join(','),
      sorted(controller.getAvailableTopicIdsForApi()).join(','),
      sorted(controller.selectedTopicIds).join(','),
      controller.showLemmasWithoutTopic,
    ].join('|');
  }
}
