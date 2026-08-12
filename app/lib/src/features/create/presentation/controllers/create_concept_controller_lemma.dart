part of 'create_concept_controller.dart';

extension CreateConceptControllerLemma on CreateConceptController {
  /// Handle post-creation tasks in the background (image upload, lemma generation).
  /// Captures the initiating session token so logout/account-switch cannot orphan
  /// the upload against a missing or wrong TokenStorage value.
  void _handlePostCreationTasks(int conceptId, {String? authToken}) {
    if (_selectedImage != null) {
      final imageData = _selectedImage!;
      FlashcardService.uploadConceptImage(
        conceptId: conceptId,
        bytes: imageData.bytes,
        filename: imageData.filename,
        authToken: authToken,
      ).then((uploadResult) {
        if (uploadResult['success'] != true) {
          // Image upload failed - could show a notification here if needed
        }
      }).catchError((error) {
        // Image upload error - silently handle
      });
    }

    if (_selectedLanguages.isNotEmpty) {
      FlashcardService.generateCardsForConcepts(
        conceptIds: [conceptId],
        languages: _selectedLanguages,
        authToken: authToken,
      ).then((lemmaResult) {
        if (lemmaResult['success'] == true) {
          _pollCardSetupStatus(conceptIds: [conceptId], authToken: authToken);
        } else {
          _notifyLemmaGenerationComplete(conceptId);
        }
      }).catchError((error) {
        _notifyLemmaGenerationComplete(conceptId);
      });
    } else {
      _notifyLemmaGenerationComplete(conceptId);
    }
  }

  void _notifyLemmaGenerationComplete(int conceptId) {
    _notifyLemmaGenerationCompleteForAll([conceptId]);
  }

  void _notifyLemmaGenerationCompleteForAll(List<int> conceptIds) {
    if (onLemmaGenerationComplete == null) return;
    final languageVisibility = <String, bool>{};
    final languagesToShow = <String>[];

    for (final langCode in _selectedLanguages) {
      languageVisibility[langCode] = true;
      languagesToShow.add(langCode);
    }

    final visibility =
        languageVisibility.isNotEmpty ? languageVisibility : null;
    final languages = languagesToShow.isNotEmpty ? languagesToShow : null;

    for (final conceptId in conceptIds) {
      unawaited(
        onLemmaGenerationComplete!(conceptId, visibility, languages),
      );
    }
  }

  /// Refreshes daily quota from the API (e.g. after card setup completes).
  Future<void> refreshDailyQuotaFromApi() async {
    final userId = _authProvider.currentUser?.id;
    if (!_authProvider.isLoggedIn || userId == null) return;
    final result = await ConceptService.getDailyQuota();
    if (result['success'] != true) return;
    applyDailyQuotaFromApi(result['data'] as Map<String, dynamic>?);
    _notifyCreateConceptListeners();
  }

  void _pollCardSetupStatus({
    required List<int> conceptIds,
    String? authToken,
  }) {
    if (conceptIds.isEmpty) return;
    _isLemmaGenerationInProgress = true;
    _notifyCreateConceptListeners();

    const pollInterval = Duration(milliseconds: 500);
    const maxAttempts = 240;

    final lastNotifiedPhase = <int, String>{};
    int attempt = 0;

    Future<void> poll() async {
      if (attempt >= maxAttempts) {
        _isLemmaGenerationInProgress = false;
        _notifyCreateConceptListeners();
        _notifyLemmaGenerationCompleteForAll(conceptIds);
        return;
      }

      await Future.delayed(pollInterval);
      attempt++;

      try {
        var allComplete = true;
        var anySucceeded = false;

        for (final conceptId in conceptIds) {
          Map<String, dynamic>? statusData;
          try {
            statusData = await ApiClient().get(
              '/concepts/$conceptId/card-setup-status',
              authTokenOverride: authToken,
            ) as Map<String, dynamic>?;
          } on ApiException catch (e) {
            if (e.statusCode == 404) {
              allComplete = false;
              continue;
            }
            rethrow;
          }

          if (statusData == null) {
            allComplete = false;
            continue;
          }

          final lemmas = statusData['lemmas'] as Map<String, dynamic>? ?? {};
          final gbStatus =
              statusData['grammar_breakdown'] as String? ?? 'pending';
          final setupComplete = statusData['setup_complete'] as bool? ?? false;
          final setupSucceeded =
              statusData['setup_succeeded'] as bool? ?? false;

          final phaseKey = _cardSetupPhaseKey(lemmas, gbStatus, setupComplete);
          if (lastNotifiedPhase[conceptId] != phaseKey) {
            lastNotifiedPhase[conceptId] = phaseKey;
            if (onCardSetupPartialUpdate != null) {
              await onCardSetupPartialUpdate!(conceptId);
            }
          }

          if (!setupComplete) {
            allComplete = false;
          } else if (setupSucceeded) {
            anySucceeded = true;
          }
        }

        if (allComplete) {
          _isLemmaGenerationInProgress = false;
          _notifyCreateConceptListeners();
          await refreshDailyQuotaFromApi();
          _notifyLemmaGenerationCompleteForAll(conceptIds);
          if (anySucceeded) {
            for (final id in conceptIds) {
              unawaited(
                LemmaAudioService.generateAudioForConcept(
                  id,
                  authToken: authToken,
                ),
              );
            }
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

  String _cardSetupPhaseKey(
    Map<String, dynamic> lemmas,
    String gbStatus,
    bool setupComplete,
  ) {
    final lemmaParts = lemmas.entries
        .map((e) => '${e.key}:${e.value}')
        .toList()
      ..sort();
    return '${lemmaParts.join(',')}|gb:$gbStatus|done:$setupComplete';
  }
}
