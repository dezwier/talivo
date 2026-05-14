part of 'create_concept_controller.dart';

extension CreateConceptControllerLemma on CreateConceptController {
  /// Handle post-creation tasks in the background (image upload, lemma generation)
  void _handlePostCreationTasks(int conceptId) {
    if (_selectedImage != null) {
      final imageData = _selectedImage!;
      FlashcardService.uploadConceptImage(
        conceptId: conceptId,
        bytes: imageData.bytes,
        filename: imageData.filename,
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
      ).then((lemmaResult) {
        final jobIds = lemmaResult['data']?['job_ids'] as List<dynamic>?;
        if (jobIds != null && jobIds.isNotEmpty) {
          _pollForLemmaCompletion(
            jobIds.cast<String>(),
            conceptId: conceptId,
          );
        } else if (lemmaResult['success'] == true) {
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
    if (onLemmaGenerationComplete != null) {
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

  void _pollForLemmaCompletion(List<String> jobIds, {required int conceptId}) {
    _isLemmaGenerationInProgress = true;
    _notifyCreateConceptListeners();

    const pollInterval = Duration(milliseconds: 500);
    const maxAttempts = 240;

    int attempt = 0;

    Future<void> poll() async {
      if (attempt >= maxAttempts) {
        _isLemmaGenerationInProgress = false;
        _notifyCreateConceptListeners();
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

        if (completed + failed + notFound == jobIds.length) {
          _isLemmaGenerationInProgress = false;
          _notifyCreateConceptListeners();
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
}
