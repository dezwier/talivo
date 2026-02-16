import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/create/data/card_generation_background_service.dart';

enum GenerationType { lemmas }

class CardGenerationState extends ChangeNotifier {
  // Progress tracking for lemma/image generation
  int? _totalConcepts;
  int _currentConceptIndex = 0;
  String? _currentConceptTerm;
  List<String> _currentConceptMissingLanguages = [];
  int _conceptsProcessed = 0;
  int _cardsCreated = 0;
  List<String> _errors = [];
  bool _isCancelled = false;
  bool _isCancelling = false;  // true after user tapped Cancel, until the in-flight card finishes
  bool _isGeneratingCards = false;
  GenerationType _generationType = GenerationType.lemmas;
  double _sessionCostUsd = 0.0;
  
  Timer? _progressPollTimer;

  // Getters
  int? get totalConcepts => _totalConcepts;
  int get currentConceptIndex => _currentConceptIndex;
  String? get currentConceptTerm => _currentConceptTerm;
  List<String> get currentConceptMissingLanguages => _currentConceptMissingLanguages;
  int get conceptsProcessed => _conceptsProcessed;
  int get cardsCreated => _cardsCreated;
  List<String> get errors => _errors;
  bool get isCancelled => _isCancelled;
  bool get isCancelling => _isCancelling;
  bool get isGeneratingCards => _isGeneratingCards;
  GenerationType get generationType => _generationType;
  double get sessionCostUsd => _sessionCostUsd;

  Future<void> loadExistingTaskState(int? userId) async {
    final state = await CardGenerationBackgroundService.getTaskState(userId);
    if (state != null && state['isRunning'] == true) {
      // Get missing languages for current concept
      final conceptIds = state['conceptIds'] as List<int>? ?? [];
      final conceptMissingLanguagesMap = state['conceptMissingLanguages'] as Map<int, List<String>>? ?? {};
      final currentIndex = state['currentIndex'] as int? ?? 0;
      final currentConceptMissingLanguages = <String>[];
      
      if (currentIndex < conceptIds.length) {
        final currentConceptId = conceptIds[currentIndex];
        currentConceptMissingLanguages.addAll(conceptMissingLanguagesMap[currentConceptId] ?? []);
      }
      
      _isGeneratingCards = true;
      _totalConcepts = state['totalConcepts'] as int?;
      _currentConceptIndex = currentIndex;
      _currentConceptTerm = state['currentTerm'] as String?;
      _currentConceptMissingLanguages = currentConceptMissingLanguages;
      _conceptsProcessed = state['conceptsProcessed'] as int? ?? 0;
      _cardsCreated = state['cardsCreated'] as int? ?? 0;
      _sessionCostUsd = state['sessionCostUsd'] as double? ?? 0.0;
      _errors = List<String>.from(state['errors'] as List? ?? []);
      _isCancelled = state['isCancelled'] as bool? ?? false;
      _isCancelling = _isCancelled;  // if we restored and task is cancelled, we're in cancelling until task stops
      notifyListeners();
    }
  }

  /// [onProgressUpdate] is called on each poll with the concept ID currently being generated, or null when task ends.
  /// [userId] is used to read user-scoped task state from persistence.
  void startProgressPolling(
    int? userId,
    VoidCallback onComplete, {
    void Function(int? currentConceptId, int totalConcepts)? onProgressUpdate,
  }) {
    _progressPollTimer?.cancel();
    final totalConcepts = _totalConcepts ?? 0;
    _progressPollTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (!_isGeneratingCards) {
        timer.cancel();
        return;
      }

      final state = await CardGenerationBackgroundService.getTaskState(userId);

      // Task has stopped (completed or finished after cancel) - only then show done/cancelled
      if (state == null || state['isRunning'] != true) {
        timer.cancel();
        _isCancelled = state?['isCancelled'] as bool? ?? false;
        _isCancelling = false;
        _isGeneratingCards = false;
        // Apply final state from prefs
        _currentConceptIndex = state?['currentIndex'] as int? ?? _currentConceptIndex;
        _currentConceptTerm = state?['currentTerm'] as String? ?? _currentConceptTerm;
        _conceptsProcessed = state?['conceptsProcessed'] as int? ?? _conceptsProcessed;
        _cardsCreated = state?['cardsCreated'] as int? ?? _cardsCreated;
        _sessionCostUsd = state?['sessionCostUsd'] as double? ?? _sessionCostUsd;
        _errors = List<String>.from(state?['errors'] as List? ?? _errors);
        onProgressUpdate?.call(null, totalConcepts);
        notifyListeners();
        onComplete();
        return;
      }

      // Get missing languages for current concept
      final conceptIds = state['conceptIds'] as List<int>? ?? [];
      final conceptMissingLanguagesMap = state['conceptMissingLanguages'] as Map<int, List<String>>? ?? {};
      final currentIndex = state['currentIndex'] as int? ?? 0;
      final currentConceptMissingLanguages = <String>[];

      if (currentIndex < conceptIds.length) {
        final currentConceptId = conceptIds[currentIndex];
        currentConceptMissingLanguages.addAll(conceptMissingLanguagesMap[currentConceptId] ?? []);
        onProgressUpdate?.call(currentConceptId, totalConcepts);
      } else {
        onProgressUpdate?.call(null, totalConcepts);
      }

      _currentConceptIndex = currentIndex;
      _currentConceptTerm = state['currentTerm'] as String?;
      _currentConceptMissingLanguages = currentConceptMissingLanguages;
      _conceptsProcessed = state['conceptsProcessed'] as int? ?? 0;
      _cardsCreated = state['cardsCreated'] as int? ?? 0;
      _sessionCostUsd = state['sessionCostUsd'] as double? ?? 0.0;
      _errors = List<String>.from(state['errors'] as List? ?? []);
      _isCancelled = false;
      notifyListeners();
    });
  }
  
  void dismissProgress() {
    _totalConcepts = null;
    _currentConceptIndex = 0;
    _currentConceptTerm = null;
    _currentConceptMissingLanguages = [];
    _conceptsProcessed = 0;
    _cardsCreated = 0;
    _errors = [];
    _isCancelled = false;
    _isCancelling = false;
    _isGeneratingCards = false;
    _generationType = GenerationType.lemmas;
    _sessionCostUsd = 0.0;
    notifyListeners();
  }
  
  /// [userId] must be the current user's id so the correct user's task is cancelled.
  Future<void> handleCancel(int? userId) async {
    if (_generationType == GenerationType.lemmas && userId != null) {
      await CardGenerationBackgroundService.cancelTask(userId: userId);
    }
    _isCancelling = true;
    notifyListeners();
  }

  void startGeneration({
    required int totalConcepts,
    required List<int> conceptIds,
    required Map<int, String> conceptTerms,
    required Map<int, List<String>> conceptMissingLanguages,
    GenerationType type = GenerationType.lemmas,
  }) {
    _isGeneratingCards = true;
    _isCancelled = false;
    _generationType = type;
    _totalConcepts = totalConcepts;
    _currentConceptIndex = 0;
    _currentConceptTerm = null;
    _currentConceptMissingLanguages = [];
    _conceptsProcessed = 0;
    _cardsCreated = 0;
    _errors = [];
    _sessionCostUsd = 0.0;
    notifyListeners();
  }

  void clearCurrentConcept() {
    _currentConceptTerm = null;
    _currentConceptMissingLanguages = [];
    notifyListeners();
  }

  @override
  void dispose() {
    _progressPollTimer?.cancel();
    super.dispose();
  }
}

