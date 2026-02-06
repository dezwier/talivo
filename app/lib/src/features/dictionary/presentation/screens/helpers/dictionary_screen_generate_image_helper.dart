import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart'
    show DictionaryController, SortOption;
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// Helper class for generate images functionality in DictionaryScreen
class DictionaryScreenGenerateImageHelper {
  final DictionaryController controller;
  final CardGenerationState cardGenerationState;
  final bool Function() getIsLoadingConcepts;
  final Function(bool) setIsLoadingConcepts;
  final BuildContext context;
  final bool Function() mounted;
  final VoidCallback setState;

  DictionaryScreenGenerateImageHelper({
    required this.controller,
    required this.cardGenerationState,
    required this.getIsLoadingConcepts,
    required this.setIsLoadingConcepts,
    required this.context,
    required this.mounted,
    required this.setState,
  });

  Future<void> handleGenerateImages() async {
    // Set loading state
    setState();
    setIsLoadingConcepts(true);
    
    try {
      // Get all concepts from DictionaryResponse with current filters applied
      // Loop through all pages to get all concepts that match the filters
      final List<PairedDictionaryItem> allFilteredItems = [];
      int currentPage = 1;
      bool hasMorePages = true;
      
      // Get effective filters (same logic as controller)
      final effectiveTopicIds = controller.getEffectiveTopicIds();
      
      // Get visible languages - use controller's visible language codes to ensure consistency
      final visibleLanguages = controller.visibleLanguageCodes;
      
      print('🟢 [Generate Images] Starting to fetch all pages with filters...');
      print('🟢 [Generate Images] Using same parameters as controller:');
      print('  - userId: ${controller.currentUser?.id}');
      print('  - visibleLanguageCodes: $visibleLanguages');
      print('  - search: ${controller.searchQuery.trim().isNotEmpty ? controller.searchQuery.trim() : null}');
      print('  - topicIds: $effectiveTopicIds');
      print('  - includeWithoutTopic: ${controller.showLemmasWithoutTopic}');
      print('  - hasImages: ${controller.getEffectiveHasImages()}');
      print('  - hasAudio: ${controller.getEffectiveHasAudio()}');
      print('  - isComplete: ${controller.getEffectiveIsComplete()}');
      
      while (hasMorePages) {
        print('🟢 [Generate Images] Fetching page $currentPage...');
        final result = await DictionaryService.instance.getDictionary(
          userId: controller.currentUser?.id,
          page: currentPage,
          pageSize: 100, // Maximum allowed page size
          sortBy: controller.sortOption == SortOption.alphabetical 
              ? 'alphabetical' 
              : (controller.sortOption == SortOption.timeCreatedRecentFirst ? 'recent' : 'random'),
          search: controller.searchQuery.trim().isNotEmpty ? controller.searchQuery.trim() : null,
          visibleLanguageCodes: visibleLanguages,
          topicIds: effectiveTopicIds,
          includeWithoutTopic: controller.showLemmasWithoutTopic,
          hasImages: controller.getEffectiveHasImages(),
          hasAudio: controller.getEffectiveHasAudio(),
          isComplete: controller.getEffectiveIsComplete(),
          leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
          learningStatus: controller.getEffectiveLearningStatus(),
        );
        
        final List<dynamic>? itemsData = result['items'] as List<dynamic>?;
        print('🟢 [Generate Images] Page $currentPage result - items: ${itemsData?.length ?? 0}');
        
        if (itemsData != null) {
          print('🟢 [Generate Images] Page $currentPage has ${itemsData.length} items');
          
          // Convert to PairedDictionaryItem
          final items = itemsData
              .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
              .toList();
          
          allFilteredItems.addAll(items);
          
          // Check if there are more pages
          hasMorePages = result['has_next'] as bool? ?? false;
          currentPage++;
          
          print('🟢 [Generate Images] Has more pages: $hasMorePages');
        } else {
          // Error or empty response, break the loop
          setState();
          setIsLoadingConcepts(false);
          if (mounted()) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Failed to load concepts for image generation'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
      }
      
      print('🟢 [Generate Images] Finished fetching. Total items: ${allFilteredItems.length}');
      
      // Include all filtered concepts (regenerate overwrites existing images)
      final conceptsToProcess = allFilteredItems;
      
      print('🟢 [Generate Images] Will process ${conceptsToProcess.length} concepts');
      
      if (conceptsToProcess.isEmpty) {
        setState();
        setIsLoadingConcepts(false);
        if (mounted()) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('No concepts found to generate images for'),
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
          );
        }
        return;
      }
      
      // Set loading state to false before starting generation
      setState();
      setIsLoadingConcepts(false);
      
      // Prepare concept data for progress tracking
      final conceptIds = conceptsToProcess.map((item) => item.conceptId).toList();
      final conceptTerms = <int, String>{};
      for (final item in conceptsToProcess) {
        conceptTerms[item.conceptId] = item.conceptTerm ?? 'Unknown';
      }
      
      // Start generation state
      cardGenerationState.startGeneration(
        totalConcepts: conceptsToProcess.length,
        conceptIds: conceptIds,
        conceptTerms: conceptTerms,
        conceptMissingLanguages: {}, // Not needed for images
        type: GenerationType.images,
      );
      
      // Generate images for each concept in a loop (overwrites existing images)
      int successCount = 0;
      int errorCount = 0;
      final List<String> errors = [];
      
      for (int i = 0; i < conceptsToProcess.length; i++) {
        // Check if cancelled
        if (cardGenerationState.isCancelled) {
          print('🟡 [Generate Images] Generation cancelled');
          break;
        }
        
        final item = conceptsToProcess[i];
        final term = item.conceptTerm ?? item.sourceCard?.translation ?? '';
        
        // Update progress
        cardGenerationState.updateImageGenerationProgress(
          currentIndex: i,
          currentTerm: term,
          imagesCreated: successCount,
          errors: errors,
        );
        
        if (term.isEmpty) {
          print('🟡 [Generate Images] Skipping concept ${item.conceptId} - no term available');
          errorCount++;
          errors.add('Concept ${item.conceptId}: No term available');
          continue;
        }
        
        print('🟢 [Generate Images] Generating image ${i + 1}/${conceptsToProcess.length} for concept ${item.conceptId} ($term)');
        
        try {
          final requestBody = <String, dynamic>{
            'concept_id': item.conceptId,
            'term': term,
          };
          
          if (item.conceptDescription != null && item.conceptDescription!.isNotEmpty) {
            requestBody['description'] = item.conceptDescription;
          }
          
          if (item.topicId != null) {
            requestBody['topic_id'] = item.topicId;
          }
          
          if (item.topicDescription != null && item.topicDescription!.isNotEmpty) {
            requestBody['topic_description'] = item.topicDescription;
          }
          
          // When Redis is set, API returns JSON with job_id — poll until completed
          final bodyBytes = await ApiClient().postBytes('/concept-image/generate', body: requestBody);

          bool completed = true; // sync response = success
          if (bodyBytes.length < 1024 &&
              bodyBytes.isNotEmpty &&
              bodyBytes[0] == 0x7B /* '{' */) {
            try {
              final json = jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>?;
              final jobId = json?['job_id'] as String?;
              if (jobId != null && jobId.isNotEmpty) {
                completed = false;
                const pollInterval = Duration(milliseconds: 1500);
                const timeout = Duration(minutes: 2);
                final deadline = DateTime.now().add(timeout);
                while (DateTime.now().isBefore(deadline)) {
                  if (cardGenerationState.isCancelled) break;
                  await Future<void>.delayed(pollInterval);
                  final statusJson = await ApiClient().get('/concept-image/status/$jobId')
                      as Map<String, dynamic>?;
                  final status = statusJson?['status'] as String?;
                  if (status == 'completed') {
                    completed = true;
                    break;
                  }
                  if (status == 'failed' || statusJson?['error'] != null) {
                    final err = statusJson?['error'] as String? ?? 'Generation failed';
                    throw ApiException(err);
                  }
                }
                if (!completed) {
                  throw ApiException('Image generation timed out');
                }
              }
            } catch (e) {
              if (e is ApiException) rethrow;
              completed = false;
            }
          }

          if (completed) {
            successCount++;
            print('✅ [Generate Images] Successfully generated image for concept ${item.conceptId}');
          } else {
            throw ApiException('No image data received');
          }

          // Update progress with success
          cardGenerationState.updateImageGenerationProgress(
            currentIndex: i + 1,
            currentTerm: i + 1 < conceptsToProcess.length
                ? (conceptsToProcess[i + 1].conceptTerm ?? 'Unknown')
                : null,
            imagesCreated: successCount,
            errors: errors,
          );
        } on ApiException catch (e) {
          errorCount++;
          final errorMessage = e.message;
          errors.add('Concept ${item.conceptId} ($term): $errorMessage');
          print('❌ [Generate Images] Failed to generate image for concept ${item.conceptId}: $errorMessage');
          
          // Update progress with error
          cardGenerationState.updateImageGenerationProgress(
            currentIndex: i + 1,
            currentTerm: i + 1 < conceptsToProcess.length 
                ? (conceptsToProcess[i + 1].conceptTerm ?? 'Unknown')
                : null,
            imagesCreated: successCount,
            errors: errors,
          );
        } catch (e) {
          errorCount++;
          final errorMsg = 'Error: ${e.toString()}';
          errors.add('Concept ${item.conceptId} ($term): $errorMsg');
          print('❌ [Generate Images] Exception generating image for concept ${item.conceptId}: $e');
          
          // Update progress with error
          cardGenerationState.updateImageGenerationProgress(
            currentIndex: i + 1,
            currentTerm: i + 1 < conceptsToProcess.length 
                ? (conceptsToProcess[i + 1].conceptTerm ?? 'Unknown')
                : null,
            imagesCreated: successCount,
            errors: errors,
          );
        }
      }
      
      // Mark generation as complete
      cardGenerationState.updateImageGenerationProgress(
        currentIndex: conceptsToProcess.length,
        currentTerm: null,
        imagesCreated: successCount,
        errors: errors,
        isComplete: true,
      );
      
      // Show completion message
      if (mounted()) {
        final message = 'Generated images: $successCount success, $errorCount errors';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: errorCount > 0 ? Colors.orange : Colors.green,
            duration: const Duration(seconds: 4),
            action: errors.isNotEmpty
                ? SnackBarAction(
                    label: 'Details',
                    textColor: Colors.white,
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Image Generation Errors'),
                          content: SingleChildScrollView(
                            child: Text(errors.join('\n')),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      );
                    },
                  )
                : null,
          ),
        );
      }
      
      print('🟢 [Generate Images] Completed: $successCount success, $errorCount errors');
    } catch (e) {
      setState();
      setIsLoadingConcepts(false);
      if (mounted()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

