part of 'create_concept_controller.dart';

extension CreateConceptControllerCreate on CreateConceptController {
  /// Create a concept with optional lemmas and image
  Future<CreateConceptResult> createConcept() async {
    final userId = _authProvider.currentUser?.id;
    if (userId == null) {
      return CreateConceptResult(
        success: false,
        message: 'You must be logged in to create concepts',
      );
    }

    final term = _term.trim();
    if (term.isEmpty) {
      return CreateConceptResult(
        success: false,
        message: 'Please enter a term',
      );
    }

    await _syncLanguagesForCreate();

    _isCreatingConcept = true;
    _notifyCreateConceptListeners();

    DateTime? photoCreatedAt;
    if (_selectedImage != null) {
      final exifMeta = _cachedExifMetadata ??
          await readExifPhotoMetadataFromBytes(_selectedImage!.bytes);
      photoCreatedAt = exifMeta.photoCreatedAt;
    }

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
      _notifyCreateConceptListeners();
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
      _notifyCreateConceptListeners();
      return CreateConceptResult(
        success: false,
        message: 'Concept created but ID is missing',
      );
    }

    _isCreatingConcept = false;
    _notifyCreateConceptListeners();

    _handlePostCreationTasks(conceptId);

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

    return CreateConceptResult(
      success: true,
      conceptId: conceptId,
      languageVisibility: languageVisibility.isNotEmpty ? languageVisibility : null,
      languagesToShow: languagesToShow.isNotEmpty ? languagesToShow : null,
      warningMessage: null,
      cardsCreatedToday: cardsCreatedToday,
      cardsRemainingToday: cardsRemainingToday,
    );
  }

  /// Create multiple concepts from [inputs]. Topic selection applies to all.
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

    await _syncLanguagesForCreate();

    _isCreatingConcept = true;
    _notifyCreateConceptListeners();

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
    _notifyCreateConceptListeners();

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
}
