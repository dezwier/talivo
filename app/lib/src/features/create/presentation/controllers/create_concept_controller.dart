import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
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
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';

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
  final String? warningMessage; // For non-critical errors (e.g., image upload failed)
  /// Concepts created today (UTC); set when creation succeeds.
  final int? cardsCreatedToday;
  /// Remaining concept creations allowed today; set when creation succeeds.
  final int? cardsRemainingToday;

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
  });
}

class CreateConceptController extends ChangeNotifier {
  final AuthProvider _authProvider;
  final TopicsProvider _topicsProvider;
  final LanguagesProvider _languagesProvider;
  
  // Form state (legacy single-slot for backward compat)
  String _term = '';
  String _description = '';
  String _attribution = '';
  List<Topic> _selectedTopics = [];
  List<String> _selectedLanguages = [];
  SelectedImageData? _selectedImage;
  /// EXIF read when image was selected (used at create time so we don't lose metadata if file is re-encoded)
  ExifPhotoMetadata? _cachedExifMetadata;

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

  // Callback for when lemma generation completes
  Function(int conceptId, Map<String, bool>? languageVisibility, List<String>? languagesToShow)? onLemmaGenerationComplete;

  CreateConceptController(
    this._authProvider,
    this._topicsProvider,
    this._languagesProvider,
  ) {
    // Listen to auth provider changes
    _authProvider.addListener(_onAuthChanged);
    // Listen to providers to update local state
    _topicsProvider.addListener(_onTopicsChanged);
    _languagesProvider.addListener(_onLanguagesChanged);
    // Load initial data
    _updateTopics();
    _updateLanguages();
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
    // Remove selected topics that are no longer in the available topics (e.g., private topic after logout)
    _selectedTopics.removeWhere((selected) => !topics.any((t) => t.id == selected.id));
    notifyListeners();
  }
  
  void _updateLanguages() {
    _setDefaultLanguages();
    notifyListeners();
  }
  
  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _topicsProvider.removeListener(_onTopicsChanged);
    _languagesProvider.removeListener(_onLanguagesChanged);
    super.dispose();
  }

  // Getters
  String get term => _term;
  String get description => _description;
  String get attribution => _attribution;
  List<Topic> get selectedTopics => _selectedTopics;
  List<String> get selectedLanguages => _selectedLanguages;
  SelectedImageData? get selectedImage => _selectedImage;
  bool get isCreatingConcept => _isCreatingConcept;

  /// Remaining concept creations allowed today. Null until quota is loaded.
  int? get cardsRemainingToday => _cardsRemainingToday;

  /// Max card slots in create screen (batch size only).
  /// Free users can prepare up to 5 cards, premium users up to 20 cards.
  /// Daily quota is enforced during creation, not while adding slots.
  int get maxSlotsForCreate {
    if (!_authProvider.isLoggedIn) return 1;
    final user = _authProvider.currentUser!;
    final tierCap = user.isSubscriber ? 20 : 5;
    return tierCap;
  }

  /// Number of card slots (always >= 1).
  int get slotCount => _slots.length;
  /// Slot at [index] (image + exif). Valid for index in 0..slotCount-1.
  CardSlotData slotAt(int index) => _slots[index];
  /// Add a new slot and notify.
  void addSlot() {
    _slots.add(CardSlotData());
    notifyListeners();
  }
  /// Remove slot at [index]. Keeps at least one slot.
  void removeSlot(int index) {
    if (_slots.length <= 1) return;
    _slots.removeAt(index);
    notifyListeners();
  }
  /// Set image for slot [index]. Optionally reads EXIF in background.
  void setSlotImage(int index, SelectedImageData? image) {
    if (index < 0 || index >= _slots.length) return;
    _slots[index].image = image;
    _slots[index].cachedExifMetadata = null;
    if (image != null) {
      final slot = _slots[index];
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }
  SelectedImageData? getSlotImage(int index) {
    if (index < 0 || index >= _slots.length) return null;
    return _slots[index].image;
  }
  /// Insert slots after [index]: current slot gets images[0], then (images.length - 1) new slots with the rest. EXIF read for new slots in background.
  void insertSlotsAfter(int index, List<SelectedImageData> images) {
    if (images.isEmpty || index < 0 || index >= _slots.length) return;
    setSlotImage(index, images[0]);
    for (var i = 1; i < images.length; i++) {
      final insertAt = index + i;
      final image = images[i];
      _slots.insert(insertAt, CardSlotData(image: image));
      final slot = _slots[insertAt];
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  /// Append new slots at the end with the given images. EXIF read for each in background. Never exceeds [maxSlotsForCreate].
  void appendSlots(List<SelectedImageData> images) {
    if (images.isEmpty) return;
    final maxNew = maxSlotsForCreate - _slots.length;
    if (maxNew <= 0) return;
    final toAdd = images.length > maxNew ? images.sublist(0, maxNew) : images;
    for (final image in toAdd) {
      final slot = CardSlotData(image: image);
      _slots.add(slot);
      readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
        if (slot.image == image && meta.photoCreatedAt != null) {
          slot.cachedExifMetadata = meta;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  /// Indices of slots that have no image (empty), in order.
  List<int> get emptySlotIndices {
    final list = <int>[];
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i].image == null) list.add(i);
    }
    return list;
  }
  bool get isLemmaGenerationInProgress => _isLemmaGenerationInProgress;
  bool get isLoadingTopics => _topicsProvider.isLoading;
  bool get isLoadingLanguages => _languagesProvider.isLoading;
  /// Topics the user can add cards to: own topics plus co-owned shared topics.
  List<Topic> get topics {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) return [];
    return _topicsProvider.topics
        .where((topic) =>
            topic.userTopicOwner == true || topic.createdByUserId == userId)
        .toList();
  }
  List<Language> get languages => _languagesProvider.languages;
  int? get userId => _authProvider.currentUser?.id;
  User? get currentUser => _authProvider.currentUser;
  bool get isLoggedIn => _authProvider.isLoggedIn;

  // Setters (no notifyListeners so typing in caption/term/attribution doesn't rebuild the section)
  void setTerm(String value) {
    if (_term != value) {
      _term = value;
    }
  }

  void setDescription(String value) {
    if (_description != value) {
      _description = value;
    }
  }

  void setAttribution(String value) {
    if (_attribution != value) {
      _attribution = value;
    }
  }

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

  void setSelectedLanguages(List<String> languages) {
    if (_selectedLanguages != languages) {
      _selectedLanguages = languages;
      notifyListeners();
    }
  }

  void setSelectedImage(SelectedImageData? image) {
    if (_selectedImage != image) {
      _selectedImage = image;
      _cachedExifMetadata = null;
      if (image != null) {
        // Read EXIF from bytes (no-op on web; uses temp file on mobile/desktop)
        readExifPhotoMetadataFromBytes(image.bytes).then((meta) {
          if (_selectedImage == image && meta.photoCreatedAt != null) {
            _cachedExifMetadata = meta;
            notifyListeners();
          }
        });
      }
      notifyListeners();
    }
  }


  /// Refresh topics from provider
  Future<void> loadTopics() async {
    await _topicsProvider.refresh();
  }

  /// Refresh languages from provider
  Future<void> loadLanguages() async {
    await _languagesProvider.refresh();
  }

  /// Always sync selected languages from logged-in user's native and learning languages.
  /// Concepts are always created in these two languages (no UI selection).
  void _setDefaultLanguages() {
    final currentUser = _authProvider.currentUser;
    final languages = _languagesProvider.languages;
    if (currentUser == null || languages.isEmpty) {
      return;
    }

    final userLanguages = <String>[];

    if (currentUser.langNative.isNotEmpty) {
      final nativeLangExists = languages.any((lang) => lang.code == currentUser.langNative);
      if (nativeLangExists) {
        userLanguages.add(currentUser.langNative);
      }
    }

    if (currentUser.langLearning != null && currentUser.langLearning!.isNotEmpty) {
      final learningLangExists = languages.any((lang) => lang.code == currentUser.langLearning);
      if (learningLangExists && !userLanguages.contains(currentUser.langLearning)) {
        userLanguages.add(currentUser.langLearning!);
      }
    }

    if (userLanguages.isNotEmpty && _listEquals(_selectedLanguages, userLanguages) != true) {
      _selectedLanguages = userLanguages;
      notifyListeners();
    }
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Handle post-creation tasks in the background (image upload, lemma generation)
  void _handlePostCreationTasks(int conceptId) {
    // Handle image upload in background if provided
    if (_selectedImage != null) {
      final imageData = _selectedImage!;
      FlashcardService.uploadConceptImage(
        conceptId: conceptId,
        bytes: imageData.bytes,
        filename: imageData.filename,
      ).then((uploadResult) {
        if (uploadResult['success'] != true) {
          // Image upload failed - could show a notification here if needed
          // For now, we'll just log it silently
        }
      }).catchError((error) {
        // Image upload error - silently handle
      });
    }

    // Handle lemma generation in background if languages are selected
    if (_selectedLanguages.isNotEmpty) {
      // Start generating lemmas - this now returns immediately with job IDs
      FlashcardService.generateCardsForConcepts(
        conceptIds: [conceptId],
        languages: _selectedLanguages,
      ).then((lemmaResult) {
        // Check if we got job IDs (async format)
        final jobIds = lemmaResult['data']?['job_ids'] as List<dynamic>?;
        if (jobIds != null && jobIds.isNotEmpty) {
          // Poll for completion in the background
          _pollForLemmaCompletion(
            jobIds.cast<String>(),
            conceptId: conceptId,
          );
        } else if (lemmaResult['success'] == true) {
          // Old synchronous format - already complete
          _notifyLemmaGenerationComplete(conceptId);
        }
        // If generation failed, we don't notify - drawer will still open with empty lemmas
      }).catchError((error) {
        // Error generating lemmas - still open drawer
        _notifyLemmaGenerationComplete(conceptId);
      });
    } else {
      // No languages selected - notify immediately
      _notifyLemmaGenerationComplete(conceptId);
    }
  }

  /// Notify that lemma generation is complete
  void _notifyLemmaGenerationComplete(int conceptId) {
    if (onLemmaGenerationComplete != null) {
      // Build language visibility map
      final languageVisibility = <String, bool>{};
      final languagesToShow = <String>[];
      
      for (final langCode in _selectedLanguages) {
        languageVisibility[langCode] = true;
        languagesToShow.add(langCode);
      }
      
      onLemmaGenerationComplete!(
        conceptId,
        languageVisibility.isNotEmpty ? languageVisibility : null,
        languagesToShow.isNotEmpty ? languagesToShow : null,
      );
    }
  }

  /// Poll for lemma generation completion in the background
  void _pollForLemmaCompletion(List<String> jobIds, {required int conceptId}) {
    _isLemmaGenerationInProgress = true;
    notifyListeners();

    const pollInterval = Duration(milliseconds: 500);
    const maxAttempts = 240; // 2 minutes max

    int attempt = 0;

    Future<void> poll() async {
      if (attempt >= maxAttempts) {
        _isLemmaGenerationInProgress = false;
        notifyListeners();
        _notifyLemmaGenerationComplete(conceptId);
        return;
      }

      await Future.delayed(pollInterval);
      attempt++;

      try {
        final statusData = await ApiClient().post(
          '/lemmas/status-batch',
          body: {'job_ids': jobIds},
        ) as Map<String, dynamic>;

        final jobs = statusData['jobs'] as List<dynamic>? ?? [];

        int completed = 0;
        int failed = 0;
        int notFound = 0;

        for (final job in jobs) {
          final jobMap = job as Map<String, dynamic>;
          final status = jobMap['status'] as String?;

          if (status == 'completed') {
            completed++;
          } else if (status == 'failed') {
            failed++;
          } else if (status == 'not_found') {
            notFound++;
          }
        }

        // Treat not_found as terminal so we stop polling when jobs are missing/expired
        if (completed + failed + notFound == jobIds.length) {
          _isLemmaGenerationInProgress = false;
          notifyListeners();
          _notifyLemmaGenerationComplete(conceptId);
          if (failed == 0) {
            unawaited(LemmaAudioService.generateAudioForConcept(conceptId));
          }
          return;
        }

        poll();
      } on ApiException {
        poll();
      } catch (e) {
        poll();
      }
    }

    poll();
  }

  /// Create a concept with optional lemmas and image
  /// Returns CreateConceptResult with success status and any relevant data
  Future<CreateConceptResult> createConcept() async {
    // Check if user is logged in
    final userId = _authProvider.currentUser?.id;
    if (userId == null) {
      return CreateConceptResult(
        success: false,
        message: 'You must be logged in to create concepts',
      );
    }

    // Validate term is not empty
    final term = _term.trim();
    if (term.isEmpty) {
      return CreateConceptResult(
        success: false,
        message: 'Please enter a term',
      );
    }

    _isCreatingConcept = true;
    notifyListeners();

    // Use EXIF from when image was selected, or read now if not cached (e.g. from before we cached)
    DateTime? photoCreatedAt;
    if (_selectedImage != null) {
      final exifMeta = _cachedExifMetadata ??
          await readExifPhotoMetadataFromBytes(_selectedImage!.bytes);
      photoCreatedAt = exifMeta.photoCreatedAt;
    }

    // Always create the concept first
    final topicIds = _selectedTopics.map((t) => t.id).toList();
    final createResult = await FlashcardService.createConceptOnly(
      term: term,
      description: _description.trim().isNotEmpty ? _description.trim() : null,
      attribution: _attribution.trim().isNotEmpty ? _attribution.trim() : null,
      topicIds: topicIds.isNotEmpty ? topicIds : null,
      userId: userId,
      photoCreatedAt: photoCreatedAt,
    );

    if (createResult['success'] != true) {
      _isCreatingConcept = false;
      notifyListeners();
      return CreateConceptResult(
        success: false,
        message: createResult['message'] as String? ?? 'Failed to create concept',
      );
    }

    final data = createResult['data'] as Map<String, dynamic>?;
    final conceptData = data?['concept'] as Map<String, dynamic>? ?? data;
    final conceptId = conceptData?['id'] as int?;
    final cardsCreatedToday = data?['cards_created_today'] as int?;
    final cardsRemainingToday = data?['cards_remaining_today'] as int?;

    if (conceptId == null) {
      _isCreatingConcept = false;
      notifyListeners();
      return CreateConceptResult(
        success: false,
        message: 'Concept created but ID is missing',
      );
    }

    // Clear creating state immediately - return control to UI
    _isCreatingConcept = false;
    notifyListeners();

    // Handle everything else in the background (image upload, lemma generation)
    _handlePostCreationTasks(conceptId);

    // Build language visibility map - show all selected languages, plus English if available
    final languageVisibility = <String, bool>{};
    final languagesToShow = <String>[];

    // Add selected languages
    for (final langCode in _selectedLanguages) {
      languageVisibility[langCode] = true;
      languagesToShow.add(langCode);
    }

    // If no languages selected, show all available languages (or at least English)
    if (_selectedLanguages.isEmpty) {
      // Show all languages that might have been created
      // The drawer will fetch and show what's available
      languageVisibility['en'] = true;
      languagesToShow.add('en');
    }

    return CreateConceptResult(
      success: true,
      conceptId: conceptId,
      languageVisibility: languageVisibility.isNotEmpty ? languageVisibility : null,
      languagesToShow: languagesToShow.isNotEmpty ? languagesToShow : null,
      warningMessage: null, // Warnings handled in background tasks
      cardsCreatedToday: cardsCreatedToday,
      cardsRemainingToday: cardsRemainingToday,
    );
  }

  /// Clear form after successful creation
  void clearForm() {
    _term = '';
    _description = '';
    _attribution = '';
    _selectedImage = null;
    _cachedExifMetadata = null;
    // Keep selected topics and languages (languages always follow user profile)
    notifyListeners();
  }

  /// Reset to a single empty slot (call after successful batch create).
  void clearAllSlots() {
    _slots.clear();
    _slots.add(CardSlotData());
    notifyListeners();
  }

  /// Create multiple concepts from [inputs]. Topic selection applies to all.
  /// Returns result with first conceptId and full conceptIds list; on quota error stops and returns partial success.
  Future<CreateConceptResult> createConcepts(List<CardCreateInput> inputs) async {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) {
      return CreateConceptResult(
        success: false,
        message: 'You must be logged in to create concepts',
      );
    }
    final validInputs = inputs.where((e) => e.term.trim().isNotEmpty).toList();
    if (validInputs.isEmpty) {
      return CreateConceptResult(
        success: false,
        message: 'Please enter a caption for at least one card',
      );
    }

    _isCreatingConcept = true;
    notifyListeners();

    final topicIds = _selectedTopics.map((t) => t.id).toList();
    final conceptIds = <int>[];
    String? failureMessage;
    int? cardsCreatedToday;
    int? cardsRemainingToday;

    for (final input in validInputs) {
      final term = input.term.trim();
      final description = input.description?.trim();
      final attribution = input.attribution?.trim();
      final createResult = await FlashcardService.createConceptOnly(
        term: term,
        description: description != null && description.isNotEmpty ? description : null,
        attribution: attribution != null && attribution.isNotEmpty ? attribution : null,
        topicIds: topicIds.isNotEmpty ? topicIds : null,
        userId: userId,
        photoCreatedAt: input.photoCreatedAt,
      );

      if (createResult['success'] != true) {
        failureMessage = createResult['message'] as String? ?? 'Failed to create concept';
        break;
      }

      final data = createResult['data'] as Map<String, dynamic>?;
      final conceptData = data?['concept'] as Map<String, dynamic>? ?? data;
      final conceptId = conceptData?['id'] as int?;
      if (conceptId != null) {
        conceptIds.add(conceptId);
        cardsCreatedToday = data?['cards_created_today'] as int?;
        cardsRemainingToday = data?['cards_remaining_today'] as int?;
      }

      if (input.image != null && conceptId != null) {
        FlashcardService.uploadConceptImage(
          conceptId: conceptId,
          bytes: input.image!.bytes,
          filename: input.image!.filename,
        ).catchError((_) => <String, dynamic>{});
      }
    }

    _isCreatingConcept = false;
    notifyListeners();

    if (conceptIds.isEmpty) {
      return CreateConceptResult(
        success: false,
        message: failureMessage ?? 'No concepts were created',
      );
    }

    if (_selectedLanguages.isNotEmpty) {
      final lemmaResult = await FlashcardService.generateCardsForConcepts(
        conceptIds: conceptIds,
        languages: _selectedLanguages,
      );
      final jobIds = lemmaResult['data']?['job_ids'] as List<dynamic>?;
      if (jobIds != null && jobIds.isNotEmpty) {
        _pollForLemmaCompletion(
          jobIds.cast<String>(),
          conceptId: conceptIds.first,
        );
      } else if (lemmaResult['success'] == true) {
        _notifyLemmaGenerationComplete(conceptIds.first);
      }
    } else {
      _notifyLemmaGenerationComplete(conceptIds.first);
    }

    final languageVisibility = <String, bool>{};
    final languagesToShow = <String>[];
    for (final langCode in _selectedLanguages) {
      languageVisibility[langCode] = true;
      languagesToShow.add(langCode);
    }
    if (_selectedLanguages.isEmpty) {
      languageVisibility['en'] = true;
      languagesToShow.add('en');
    }

    if (cardsRemainingToday != null) {
      final user = _authProvider.currentUser;
      if (user?.isAdmin == true) {
        _cardsRemainingToday = cardsRemainingToday;
      } else {
        final tierCap = user?.isSubscriber == true ? 100 : 5;
        _cardsRemainingToday = min(cardsRemainingToday, tierCap);
      }
    }

    return CreateConceptResult(
      success: true,
      conceptId: conceptIds.first,
      conceptIds: conceptIds,
      languageVisibility: languageVisibility.isNotEmpty ? languageVisibility : null,
      languagesToShow: languagesToShow.isNotEmpty ? languagesToShow : null,
      cardsCreatedToday: cardsCreatedToday,
      cardsRemainingToday: cardsRemainingToday,
    );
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
      } else if (!_languagesProvider.isLoading &&
          !_languagesProvider.isInitialized) {
        await loadLanguages();
      }
      _updateTopics();
      _updateLanguages();
      final userId = _authProvider.currentUser?.id;
      if (_authProvider.isLoggedIn &&
          userId != null &&
          _initializedQuotaUserId != userId) {
        final result = await ConceptService.getDailyQuota();
        if (result['success'] == true) {
          final data = result['data'] as Map<String, dynamic>?;
          final remaining = data?['remaining_today'] as int?;
          if (remaining != null) {
            final user = _authProvider.currentUser!;
            if (user.isAdmin) {
              _cardsRemainingToday = remaining;
            } else {
              final tierCap = user.isSubscriber ? 100 : 5;
              _cardsRemainingToday = min(remaining, tierCap);
            }
          }
        }
        _initializedQuotaUserId = userId;
      }
      notifyListeners();
    } finally {
      completer.complete();
      _initializeInFlight = null;
    }
  }
}

