import 'package:flutter/foundation.dart';
import 'package:archipelago/src/features/create/data/card_generation_background_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

typedef TaskStateFetcher = Future<Map<String, dynamic>?> Function(int? userId);
typedef TaskExecutor = Future<Map<String, dynamic>> Function({
  required int userId,
  String? taskAuthToken,
});
typedef TokenFetcher = Future<String?> Function();

/// Coordinates background card-generation state attach/resume for dictionary UI.
class DictionaryGenerationLifecycleHelper {
  final CardGenerationState cardGenerationState;
  final bool Function() isMounted;
  final CardProcessingStore store;
  final VoidCallback onCardGenerationComplete;
  final VoidCallback onUiStateChanged;
  final TaskStateFetcher fetchTaskState;
  final TaskExecutor executeTask;
  final TokenFetcher fetchToken;

  DictionaryGenerationLifecycleHelper({
    required this.cardGenerationState,
    required this.isMounted,
    required this.store,
    required this.onCardGenerationComplete,
    required this.onUiStateChanged,
    this.fetchTaskState = CardGenerationBackgroundService.getTaskState,
    this.executeTask = CardGenerationBackgroundService.executeTask,
    this.fetchToken = TokenStorage.getToken,
  });

  Future<void> attachAndResume(
    int? currentUserId, {
    bool refreshUiAfterAttach = false,
  }) async {
    if (currentUserId == null) return;
    await cardGenerationState.loadExistingTaskState(currentUserId);
    if (!isMounted()) return;

    if (cardGenerationState.isGeneratingCards) {
      final state = await fetchTaskState(currentUserId);
      if (isMounted() && state != null) {
        final ids = state['conceptIds'] as List<dynamic>?;
        final currentIndex = state['currentIndex'] as int? ?? 0;
        if (ids != null && ids.isNotEmpty && currentIndex < ids.length) {
          store.setCurrentlyGeneratingConceptId((ids[currentIndex] as int));
        } else {
          store.setCurrentlyGeneratingConceptId(null);
        }
      }
    }
    if (!isMounted()) return;

    cardGenerationState.startProgressPolling(
      currentUserId,
      onCardGenerationComplete,
      onProgressUpdate: (currentConceptId, _) {
        store.setCurrentlyGeneratingConceptId(currentConceptId);
      },
    );
    if (cardGenerationState.isGeneratingCards) {
      final token = await fetchToken();
      await executeTask(
        userId: currentUserId,
        taskAuthToken: token,
      ).catchError((error) {
        debugPrint('Error resuming background task: $error');
        return <String, dynamic>{
          'success': false,
          'message': 'Task failed: $error',
        };
      });
    }
    if (refreshUiAfterAttach && isMounted()) {
      onUiStateChanged();
    }
  }
}
