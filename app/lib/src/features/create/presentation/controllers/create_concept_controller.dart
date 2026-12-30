import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/create/domain/selected_image_data.dart';
import 'package:archipelago/src/utils/exif_utils.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

part 'create_concept_controller_slots.dart';
part 'create_concept_controller_lemma.dart';
part 'create_concept_controller_create.dart';

/// Per-slot data held by the controller (image + exif). Term/description/attribution come from UI at create time.
class CardSlotData {
  SelectedImageData? image;
  ExifPhotoMetadata? cachedExifMetadata;
  CardSlotData({this.image, this.cachedExifMetadata});
}

/// Input for one card when creating multiple (built by UI from text controllers + slot images).
class CardCreateInput {
  final String term;
  final String? description;
  final String? attribution;
  final SelectedImageData? image;
  final DateTime? photoCreatedAt;
  const CardCreateInput({
    required this.term,
    this.description,
    this.attribution,
    this.image,
    this.photoCreatedAt,
  });
}

/// Result of concept creation operation
class CreateConceptResult {
  final bool success;
  final String? message;
  final int? conceptId;
  /// All concept IDs from a batch create (conceptId is the first when present).
  final List<int>? conceptIds;
  final Map<String, bool>? languageVisibility;
  final List<String>? languagesToShow;
  /// The cards were made, but something after it failed (their lemmas could not be requested).
  final String? warningMessage;
  /// Concepts created today (UTC); set when creation succeeds.
  final int? cardsCreatedToday;
  /// Remaining concept creations allowed today; set when creation succeeds.
  final int? cardsRemainingToday;
  /// How many leading inputs were created; fewer than given when one failed
  /// (then [message] says why, also when [success] is true).
  final int createdCount;
  /// True when another create was still running and this one did nothing.
  final bool alreadyInProgress;

  CreateConceptResult({
    required this.success,
    this.message,
    this.conceptId,
    this.conceptIds,
    this.languageVisibility,
    this.languagesToShow,
    this.warningMessage,
    this.cardsCreatedToday,
    this.cardsRemainingToday,
    this.createdCount = 0,
    this.alreadyInProgress = false,
  });
}

/// [FlashcardService.createConceptOnly]; replaceable in tests.
typedef CreateConceptCall = Future<Map<String, dynamic>> Function({
  required String term,
  String? description,
  String? attribution,
  List<int>? topicIds,
  int? userId,
  DateTime? photoCreatedAt,
  required CardKind kind,
});

/// [FlashcardService.generateCardsForConcepts]; replaceable in tests.
typedef GenerateCardsCall = Future<Map<String, dynamic>> Function({
  required List<int> conceptIds,
  required List<String> languages,
});

class CreateConceptController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;
  final LanguagesProvider _languagesProvider;
  final CreateConceptCall _createConcept;
  final GenerateCardsCall _generateCards;

  /// The subject Create was opened from: its cards and its decks are of this kind.
  final CardKind kind;

  // Form state (legacy single-slot for backward compat)
  List<Topic> _selectedTopics = [];
  List<String> _selectedLanguages = [];
  /// EXIF read when image was selected (used at create time so we don't lose metadata if file is re-encoded)

  /// Multi-card slots: each slot holds image + cached exif. Term/description/attribution come from UI at create time.
  final List<CardSlotData> _slots = [CardSlotData()];

  // Loading states
  bool _isCreatingConcept = false;
  /// True while lemma generation jobs are in progress (polling).
  bool _isLemmaGenerationInProgress = false;
  int? _initializedQuotaUserId;
  Future<void>? _initializeInFlight;

  /// Remaining concept creations allowed today (from daily quota API). Null until loaded.
  int? _cardsRemainingToday;

  /// Server daily limit (platform config); drives batch slot cap for free users.
  int? _dailyCreationLimit;

  /// Callback for when lemma generation completes for a concept.
  Future<void> Function(
    int conceptId,
    Map<String, bool>? languageVisibility,
    List<String>? languagesToShow,
  )? onLemmaGenerationComplete;

  /// Called after each card-setup step (per-language lemma or grammar breakdown).
  Future<void> Function(int conceptId)? onCardSetupPartialUpdate;

  /// Card setup of a batch ended, finished or timed out.
  VoidCallback? onCardSetupSettled;

  CreateConceptController(
    this._authProvider,
    this._topicsProvider,
    this._languagesProvider, {
    required this.kind,
    @visibleForTesting CreateConceptCall? createConcept,
    @visibleForTesting GenerateCardsCall? generateCards,
  })  : _createConcept = createConcept ?? FlashcardService.createConceptOnly,
        _generateCards =
            generateCards ?? FlashcardService.generateCardsForConcepts {
    // Listen to auth provider changes
    _authProvider.addListener(_onAuthChanged);
    // Listen to providers to update local state
    _topicsProvider.addListener(_onTopicsChanged);
    _languagesProvider.addListener(_onLanguagesChanged);
    // Load initial data
    _updateTopics();
    _updateLanguages();
  }

  /// Card-setup polling outlives the create section (which closes on create):
  /// it still finalizes the card in the app-wide store, but stops notifying.
  bool _disposed = false;

  void _notifyCreateConceptListeners() {
    if (!_disposed) notifyListeners();
  }
  
  void _onAuthChanged() {
    // Update default languages when auth changes
    _setDefaultLanguages();
    notifyListeners();
  }
  
  void _onTopicsChanged() {
    _updateTopics();
  }
  
  void _onLanguagesChanged() {
    _updateLanguages();
  }
  
  void _updateTopics() {
    final topics = _topicsProvider.topics;
    // Remove selected topics that are no longer in the available topics (e.g., private topic
    // after logout, or a deck moved to the other kind)
    _selectedTopics.removeWhere((selected) => !topics.any((t) => t.id == selected.id && t.kind == kind));
    notifyListeners();
  }
  
  void _updateLanguages() {
    _setDefaultLanguages();
    notifyListeners();
  }
  
  @override
  void dispose() {
    _disposed = true;
    _authProvider.removeListener(_onAuthChanged);
    _topicsProvider.removeListener(_onTopicsChanged);
    _languagesProvider.removeListener(_onLanguagesChanged);
    super.dispose();
  }

  // Getters
  List<Topic> get selectedTopics => _selectedTopics;
  List<String> get selectedLanguages => _selectedLanguages;
  bool get isCreatingConcept => _isCreatingConcept;

  /// Remaining concept creations allowed today. Null until quota is loaded.
  int? get cardsRemainingToday => _cardsRemainingToday;

  /// Max card slots per create session (premium: 20; free: server daily limit).
  int get tierBatchSlotCap {
    if (!_authProvider.isLoggedIn) return 1;
    if (_authProvider.currentUser!.isSubscriber) return 20;
    return _dailyCreationLimit ?? 5;
  }

  /// Apply `/concepts/daily-quota` payload; server is source of truth for limits.
  void applyDailyQuotaFromApi(Map<String, dynamic>? data) {
    if (data == null) return;
    final limit = data['limit'] as int?;
    if (limit != null) _dailyCreationLimit = limit;
    final remaining = data['remaining_today'] as int? ?? data['remainingToday'] as int?;
    if (remaining != null) _cardsRemainingToday = remaining;
  }

  /// Max card slots in create screen: min([tierBatchSlotCap], [cardsRemainingToday]).
  /// Always at least 1 so the UI keeps a single input card.
  int get maxSlotsForCreate {
    final tierCap = tierBatchSlotCap;
    final remaining = _cardsRemainingToday;
    if (remaining == null) return tierCap;
    return max(1, min(tierCap, remaining));
  }

  /// True when daily quota (not tier batch size) caps [maxSlotsForCreate].
  bool get isDailyQuotaLimitingSlots {
    if (!_authProvider.isLoggedIn) return false;
    final remaining = _cardsRemainingToday;
    if (remaining == null) return false;
    return remaining < tierBatchSlotCap;
  }

  bool get isLemmaGenerationInProgress => _isLemmaGenerationInProgress;
  bool get isLoadingTopics => _topicsProvider.isLoading;
  /// Topics of [kind] the user can add cards to: own topics plus co-owned shared topics.
  List<Topic> get topics {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return [];
    return topicsOfKind(_topicsProvider.topics, kind)
        .where((topic) =>
            topic.userTopicOwner == true || topic.createdByUserId == userId)
        .toList();
  }
  List<Language> get languages => _languagesProvider.languages;
  int? get userId => _authProvider.currentUser?.id;
  User? get currentUser => _authProvider.currentUser;
  bool get isLoggedIn => _authProvider.isLoggedIn;

  // Setters (no notifyListeners so typing in caption/term/attribution doesn't rebuild the section)

  void setSelectedTopic(Topic? topic) {
    // Add topic if not already selected, remove if already selected (toggle)
    if (topic != null) {
      if (_selectedTopics.any((t) => t.id == topic.id)) {
        _selectedTopics.removeWhere((t) => t.id == topic.id);
      } else {
        _selectedTopics.add(topic);
      }
      notifyListeners();
    }
  }
  
  void setSelectedTopics(List<Topic> topics) {
    _selectedTopics = List.from(topics);
    notifyListeners();
  }
  
  void removeSelectedTopic(Topic topic) {
    _selectedTopics.removeWhere((t) => t.id == topic.id);
    notifyListeners();
  }

  /// Refresh topics from provider
  Future<void> loadTopics() async {
    await _topicsProvider.refresh();
  }

  /// Refresh languages from provider
  Future<void> loadLanguages() async {
    await _languagesProvider.refresh();
  }

  /// Profile languages used for lemma generation: **learning, then native** (deduped).
  /// Does not filter against the language catalog — the API validates codes.
  void _setDefaultLanguages() {
    final currentUser = _authProvider.currentUser;
    if (currentUser == null) {
      return;
    }

    final learning = (currentUser.langLearning ?? '').trim().toLowerCase();
    final native = currentUser.langNative.trim().toLowerCase();

    final userLanguages = <String>[];
    if (learning.isNotEmpty) {
      userLanguages.add(learning);
    }
    if (native.isNotEmpty && native != learning) {
      userLanguages.add(native);
    }

    if (userLanguages.isNotEmpty &&
        _listEquals(_selectedLanguages, userLanguages) != true) {
      _selectedLanguages = userLanguages;
      notifyListeners();
    }
  }

  /// Ensures the language catalog is loaded (for UI flags) and profile languages are synced.
  Future<void> _syncLanguagesForCreate() async {
    if (_languagesProvider.languages.isEmpty) {
      await loadLanguages();
    }
    _setDefaultLanguages();
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Reset to a single empty slot (call after successful batch create).
  void clearAllSlots() {
    _slots.clear();
    _slots.add(CardSlotData());
    notifyListeners();
  }

  /// Initialize the controller - sync from providers. Do not trigger provider
  /// refresh when they are still loading (avoids duplicate loads on app open).
  Future<void> initialize() async {
    if (_initializeInFlight != null) {
      await _initializeInFlight;
      return;
    }
    final completer = Completer<void>();
    _initializeInFlight = completer.future;
    try {
      if (!_topicsProvider.isLoading && _topicsProvider.topics.isEmpty) {
        await loadTopics();
      }
      if (!_languagesProvider.isLoading && !_languagesProvider.isInitialized) {
        await loadLanguages();
      }
      _updateTopics();
      _updateLanguages();
      final userId = _authProvider.currentUser?.id;
      if (_authProvider.isLoggedIn && userId != null) {
        final result = await ConceptService.getDailyQuota();
        if (result['success'] == true) {
          applyDailyQuotaFromApi(result['data'] as Map<String, dynamic>?);
        }
        if (_initializedQuotaUserId != userId) {
          _initializedQuotaUserId = userId;
        }
      }
      notifyListeners();
    } finally {
      completer.complete();
      _initializeInFlight = null;
    }
  }
}

