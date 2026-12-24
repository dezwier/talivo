import 'package:flutter/material.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_answer.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// Controller for managing lesson flow, exercise tracking, and performance.
class LearnLessonController extends ChangeNotifier {
  // Performance tracking
  final List<ExercisePerformance> _exercisePerformances = [];
  final Map<String, DateTime> _exerciseStartTimes =
      {}; // Map exercise ID to start time

  // Track DB update future so hub refresh can wait after the report is dismissed.
  Future<void>? _dbUpdateFuture;

  /// The app's id of the lesson these performances belong to, from its first answer until
  /// they are cleared: sent with the results, so a lesson sent twice is recorded once.
  String? _lessonId;
  String? get lessonId => _lessonId;

  /// Called with the lesson's id when its performances are cleared.
  void Function(String lessonId)? onCleared;

  /// Answers on the lesson's theory cards, oldest first: sent with the word answers.
  final List<TheoryAnswer> _theoryAnswers = [];

  /// Theory exercises answered in this lesson: one answer each, however often they are shown.
  final Set<String> _answeredTheoryExercises = {};

  /// Answers on the lesson's symbols, oldest first: sent with the others.
  final List<SymbolAnswer> _symbolAnswers = [];

  /// Per symbol exercise answered in this lesson, where its answer is in [_symbolAnswers]: one
  /// answer each, which answering again (Mark as correct) changes.
  final Map<String, int> _symbolAnswerIndex = {};

  /// The language of the lesson's symbols; set by the lesson that asks them.
  String symbolLanguage = '';

  /// Per word exercise, where its answer of the attempt on screen is in [_exercisePerformances]:
  /// from its first answer until the exercise is started again (shown anew, e.g. after Previous).
  final Map<String, int> _attemptPerformanceIndex = {};

  // Getters
  List<ExercisePerformance> get exercisePerformances =>
      List.unmodifiable(_exercisePerformances);
  List<TheoryAnswer> get theoryAnswers => List.unmodifiable(_theoryAnswers);
  List<SymbolAnswer> get symbolAnswers => List.unmodifiable(_symbolAnswers);

  /// Something was answered in this lesson: a word exercise, a theory card or a symbol.
  bool get hasAnswers =>
      _exercisePerformances.isNotEmpty || _theoryAnswers.isNotEmpty || _symbolAnswers.isNotEmpty;

  /// Clear all performance tracking data
  void clearPerformance() {
    final clearedLessonId = _lessonId;
    _lessonId = null;
    if (clearedLessonId != null) onCleared?.call(clearedLessonId);
    _exercisePerformances.clear();
    _theoryAnswers.clear();
    _answeredTheoryExercises.clear();
    _symbolAnswers.clear();
    _symbolAnswerIndex.clear();
    _attemptPerformanceIndex.clear();
    _exerciseStartTimes.clear();
    _dbUpdateFuture = null;
    notifyListeners();
  }

  /// Start tracking an exercise
  void startExerciseTracking(Exercise exercise) {
    // Only track interactive exercises (not a word's discovery or summary; a theory card's
    // discovery is recorded)
    if (exercise.type == ExerciseType.discovery ||
        exercise.type == ExerciseType.summary ||
        exercise.type == ExerciseType.symbolSummary) {
      return;
    }

    // Don't track if already started; a theory card's or a symbol's time restarts each time it is
    // shown (it is answered once, so time spent elsewhere after Previous does not count).
    if (_exerciseStartTimes.containsKey(exercise.id) && !exercise.isTheory && !exercise.isSymbol) {
      return;
    }

    _exerciseStartTimes[exercise.id] = DateTime.now();
    _attemptPerformanceIndex.remove(exercise.id); // a new attempt: its answer is a new entry
  }

  /// Get the full image URL from a relative path
  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }

    // Build base URL
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    } else {
      // Otherwise, prepend the API base URL
      final cleanUrl =
          imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  /// Complete tracking an exercise
  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) {
    // Only track interactive exercises (not a word's discovery or summary)
    if (exercise.type == ExerciseType.discovery ||
        exercise.type == ExerciseType.summary ||
        exercise.type == ExerciseType.symbolSummary) {
      return;
    }

    final startTime = _exerciseStartTimes[exercise.id];
    // Clear the start time so if the exercise is done again, it gets a fresh start time
    _exerciseStartTimes.remove(exercise.id);

    final endTime = DateTime.now();
    final actualStartTime = startTime ?? endTime;
    if (exercise.isTheory) {
      // A theory exercise is a theory answer, not a word performance (discovery included).
      final answer = theoryAnswerFor(exercise, outcome, start: actualStartTime, end: endTime);
      if (answer != null && _answeredTheoryExercises.add(exercise.id)) addTheoryAnswer(answer);
      return;
    }
    if (exercise.isSymbol) {
      // A symbol exercise is a symbol answer: one per exercise, changed when it is answered again
      // (Mark as correct), at the time it was first given.
      final index = _symbolAnswerIndex[exercise.id];
      final first = index == null ? null : _symbolAnswers[index];
      final answer = symbolAnswerFor(
        exercise,
        outcome,
        languageCode: symbolLanguage,
        start: first?.startTime ?? actualStartTime,
        end: first?.endTime ?? endTime,
      );
      if (answer == null) return;
      _lessonId ??= LessonService.newLessonId();
      if (index != null) {
        _symbolAnswers[index] = answer;
      } else {
        _symbolAnswerIndex[exercise.id] = _symbolAnswers.length;
        _symbolAnswers.add(answer);
      }
      notifyListeners();
      return;
    }
    final conceptId = exercise.concept.conceptIdAsInt;

    // Get concept term/translation from learning_lemma
    String? conceptTerm;
    int? learningLemmaId;
    int? learningScriptId;
    String? learningAudioPath;
    String? learningLanguageCode;
    String? learningTerm;

    final learningLemma =
        exercise.concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma != null) {
      conceptTerm = learningLemma['translation'] as String?;
      learningLemmaId = learningLemma['id'] as int?;
      learningScriptId = learningLemma['script_id'] as int?;
      learningAudioPath = learningLemma['audio_path'] as String?;
      learningLanguageCode = learningLemma['language_code'] as String?;
      learningTerm = learningLemma['translation'] as String?;
    }
    // Fallback to concept term if translation not available
    if (conceptTerm == null || conceptTerm.isEmpty) {
      conceptTerm = exercise.concept['term'] as String?;
    }

    // Get concept image URL
    final imageUrl = exercise.concept['image_url'] as String?;
    final conceptImageUrl = _getImageUrl(imageUrl);

    // The same attempt answered again (Mark as correct, or undone) changes its answer, at the
    // time it was given. Each attempt is its own entry: an exercise failed once and passed after
    // Previous and Next keeps its failure.
    final attemptIndex = _attemptPerformanceIndex[exercise.id];
    final previous =
        attemptIndex == null ? null : _exercisePerformances[attemptIndex];
    final performance = ExercisePerformance(
      exerciseId: exercise.id,
      conceptId: conceptId,
      exerciseType: exercise.type,
      conceptTerm: conceptTerm,
      conceptImageUrl: conceptImageUrl,
      learningLemmaId: learningLemmaId,
      learningScriptId: learningScriptId,
      learningAudioPath: learningAudioPath,
      learningLanguageCode: learningLanguageCode,
      learningTerm: learningTerm,
      startTime: previous?.startTime ?? actualStartTime,
      endTime: previous?.endTime ?? endTime,
      outcome: outcome,
      hintCount: hintCount ?? 0,
      failureReason: failureReason,
    );

    _lessonId ??= LessonService.newLessonId();
    if (attemptIndex != null) {
      _exercisePerformances[attemptIndex] = performance;
    } else {
      _attemptPerformanceIndex[exercise.id] = _exercisePerformances.length;
      _exercisePerformances.add(performance);
    }

    notifyListeners();
  }

  /// A theory card of the lesson was answered.
  void addTheoryAnswer(TheoryAnswer answer) {
    _lessonId ??= LessonService.newLessonId();
    _theoryAnswers.add(answer);
    notifyListeners();
  }

  /// Set the DB update future (used when syncing lesson to backend)
  void setDbUpdateFuture(Future<void> future) {
    _dbUpdateFuture = future;
  }

  /// Wait for DB update to complete if it's in progress
  Future<void> waitForDbUpdate() async {
    if (_dbUpdateFuture != null) {
      await _dbUpdateFuture;
    }
  }
}
