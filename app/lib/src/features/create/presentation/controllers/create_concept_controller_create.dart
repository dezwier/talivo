part of 'create_concept_controller.dart';

extension CreateConceptControllerCreate on CreateConceptController {

  /// Create multiple concepts from [inputs]. Topic selection applies to all.
  ///
  /// Creates them in order and stops at the first failure: then the result
  /// still succeeds when some were created, with [CreateConceptResult.message]
  /// saying why the rest were not and [CreateConceptResult.createdCount] how
  /// many leading inputs were. A second call while one runs does nothing.
  Future<CreateConceptResult> createConcepts(List<CardCreateInput> inputs) async {
    if (_isCreatingConcept) {
      return CreateConceptResult(
        success: false,
        alreadyInProgress: true,
        message: 'Cards are already being created',
      );
    }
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
    _notifyCreateConceptListeners();
    try {
      await _syncLanguagesForCreate();
      return await _createValidConcepts(validInputs, userId);
    } finally {
      _isCreatingConcept = false;
      _notifyCreateConceptListeners();
    }
  }

  Future<CreateConceptResult> _createValidConcepts(
    List<CardCreateInput> validInputs,
    int userId,
  ) async {
    final topicIds = _selectedTopics.map((t) => t.id).toList();
    final conceptIds = <int>[];
    var createdCount = 0;
    String? failureMessage;
    int? cardsCreatedToday;
    int? cardsRemainingToday;

    for (final input in validInputs) {
      final term = input.term.trim();
      final description = input.description?.trim();
      final attribution = input.attribution?.trim();
      final createResult = await _createConcept(
        term: term,
        kind: kind,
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
      createdCount++;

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

    if (conceptIds.isEmpty) {
      return CreateConceptResult(
        success: false,
        message: failureMessage ?? 'No concepts were created',
        createdCount: createdCount,
      );
    }

    String? lemmaWarning;
    if (_selectedLanguages.isNotEmpty) {
      final lemmaResult = await _generateCards(
        conceptIds: conceptIds,
        languages: _selectedLanguages,
      );
      if (lemmaResult['success'] == true) {
        _pollCardSetupStatus(conceptIds);
      } else {
        // The cards exist, without lemmas: say so, instead of leaving them looking unfinished.
        final reason = (lemmaResult['message'] as String?)?.trim() ?? '';
        lemmaWarning = [
          'The cards were created, but their translations could not be generated.',
          if (reason.isNotEmpty) reason,
        ].join(' ');
        _notifyOnceReturned(conceptIds);
      }
    } else {
      _notifyOnceReturned([conceptIds.first]);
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
      _cardsRemainingToday = cardsRemainingToday;
    }

    return CreateConceptResult(
      success: true,
      // Set when a later card failed: the first [createdCount] were created.
      message: failureMessage,
      warningMessage: lemmaWarning,
      conceptId: conceptIds.first,
      conceptIds: conceptIds,
      createdCount: createdCount,
      languageVisibility: languageVisibility.isNotEmpty ? languageVisibility : null,
      languagesToShow: languagesToShow.isNotEmpty ? languagesToShow : null,
      cardsCreatedToday: cardsCreatedToday,
      cardsRemainingToday: cardsRemainingToday,
    );
  }

  /// Done, after the caller has the result: it registers the cards as pending, and a card
  /// reported done before that would stay pending.
  void _notifyOnceReturned(List<int> conceptIds) =>
      unawaited(Future(() => _notifyLemmaGenerationCompleteForAll(conceptIds)));
}
