import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/helpers/dictionary_generation_lifecycle_helper.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

class _FakeCardGenerationState extends CardGenerationState {
  _FakeCardGenerationState({required this.generating});

  final bool generating;
  int? loadedUserId;
  int? polledUserId;

  @override
  bool get isGeneratingCards => generating;

  @override
  Future<void> loadExistingTaskState(int? userId) async {
    loadedUserId = userId;
  }

  @override
  void startProgressPolling(
    int? userId,
    void Function() onComplete, {
    void Function(int? currentConceptId, int totalConcepts)? onProgressUpdate,
  }) {
    polledUserId = userId;
  }
}

void main() {
  test('attachAndResume syncs current concept and resumes when generating', () async {
    final state = _FakeCardGenerationState(generating: true);
    final store = CardProcessingStore();
    var executeCalls = 0;
    var uiRefreshes = 0;

    final helper = DictionaryGenerationLifecycleHelper(
      cardGenerationState: state,
      isMounted: () => true,
      store: store,
      onCardGenerationComplete: () {},
      onUiStateChanged: () => uiRefreshes += 1,
      fetchTaskState: (_) async => <String, dynamic>{
        'conceptIds': <int>[11, 22, 33],
        'currentIndex': 1,
      },
      executeTask: ({required userId, taskAuthToken}) async {
        executeCalls += 1;
        return <String, dynamic>{'success': true};
      },
      fetchToken: () async => 'token',
    );

    await helper.attachAndResume(99, refreshUiAfterAttach: true);

    expect(state.loadedUserId, 99);
    expect(state.polledUserId, 99);
    expect(store.currentlyGeneratingConceptId, 22);
    expect(executeCalls, 1);
    expect(uiRefreshes, 1);
  });

  test('attachAndResume skips resume execution when not generating', () async {
    final state = _FakeCardGenerationState(generating: false);
    final store = CardProcessingStore();
    var executeCalls = 0;

    final helper = DictionaryGenerationLifecycleHelper(
      cardGenerationState: state,
      isMounted: () => true,
      store: store,
      onCardGenerationComplete: () {},
      onUiStateChanged: () {},
      fetchTaskState: (_) async => <String, dynamic>{
        'conceptIds': <int>[1],
        'currentIndex': 0,
      },
      executeTask: ({required userId, taskAuthToken}) async {
        executeCalls += 1;
        return <String, dynamic>{'success': true};
      },
    );

    await helper.attachAndResume(7);

    expect(state.loadedUserId, 7);
    expect(state.polledUserId, 7);
    expect(store.currentlyGeneratingConceptId, isNull);
    expect(executeCalls, 0);
  });
}
