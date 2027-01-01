import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_results_helper.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_answer.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// A lesson of symbols on the Symbols hub, run as a Course lesson is: the same tracking
/// ([LearnLessonController]: each exercise answered once, into a [SymbolAnswer]) and the same way
/// to the API ([LessonResultsHelper]: a draft after every answer, then the outbox, one completion
/// per lesson under one id). Its exercises are built on the phone from the board.
class SymbolLessonController extends ChangeNotifier {
  SymbolLessonController({required AuthProvider auth, Random? random})
      : _auth = auth,
        _random = random {
    _tracking.addListener(_notify);
  }

  final AuthProvider _auth;
  final Random? _random;
  final LearnLessonController _tracking = LearnLessonController();
  late final LessonResultsHelper _results = LessonResultsHelper(
    _auth,
    _tracking,
    () => _kind?.apiKind ?? SymbolLessonKind.learn.apiKind,
    nativeLanguage: () => _native,
  );

  SymbolLessonKind? _kind;
  String? _native;
  String? _learning;
  SymbolBoard? _board;
  List<Exercise> _exercises = const [];
  int _index = 0;
  bool _active = false;
  bool _showReport = false;
  Future<bool>? _recording;
  bool _disposed = false;

  /// The lesson on screen (running or its report).
  SymbolLessonKind? get kind => _kind;
  List<Exercise> get exercises => _exercises;
  int get index => _index;
  bool get isActive => _active;
  bool get showReport => _showReport;

  /// The lesson or its report covers the tab.
  bool get onScreen => _active || _showReport;
  String? get nativeLanguage => _native;
  String? get learningLanguage => _learning;

  /// The board the lesson on screen was built from: its report dresses the symbols as it does.
  SymbolBoard? get board => _board;
  List<SymbolAnswer> get symbolAnswers => _tracking.symbolAnswers;
  bool get hasAnswers => _tracking.hasAnswers;

  /// Told once a lesson's answers are on their way to the outbox, with the symbols answered: as
  /// learned for a New lesson, as reviewed for a Review. Not for a Practice, which moves no bins.
  Future<void> Function({required Set<String> learned, required Set<String> reviewed})? onAnswersKept;

  /// Completes once the finished lesson was tried: true when the API has it.
  Future<bool> get recorded => _recording ?? Future.value(false);

  /// Starts a [kind] lesson from the [board]'s [counts]; false when there is nothing to ask or a
  /// lesson is on screen already.
  bool start(
    SymbolLessonKind kind, {
    required String nativeLanguage,
    required SymbolBoard board,
    required SymbolLessonCounts counts,
  }) {
    if (onScreen) return false;
    final exercises = symbolLessonExercises(
      symbolLessonCards(kind, counts, random: _random),
      kind: kind,
      pool: board.symbols.toList(),
      board: board,
      random: _random,
    );
    if (exercises.isEmpty) return false;
    _tracking.clearPerformance();
    _tracking.symbolLanguage = board.learningLanguage;
    _recording = null;
    _kind = kind;
    _native = nativeLanguage;
    _learning = board.learningLanguage;
    _board = board;
    _exercises = exercises;
    _index = 0;
    _showReport = false;
    _active = true;
    // The handwriting model is fetched while the first exercises are read.
    unawaited(MlKitHandwritingReader.instance.prepare(board.learningLanguage));
    _notify();
    return true;
  }

  void next() {
    if (!_active || _index >= _exercises.length - 1) return;
    _index++;
    unawaited(LemmaAudioService.stop());
    _notify();
  }

  void previous() {
    if (!_active || _index == 0) return;
    _index--;
    unawaited(LemmaAudioService.stop());
    _notify();
  }

  void startExerciseTracking(Exercise exercise) => _tracking.startExerciseTracking(exercise);

  void completeExerciseTracking(
    Exercise exercise,
    ExerciseOutcome outcome, {
    int? hintCount,
    String? failureReason,
  }) {
    _tracking.completeExerciseTracking(exercise, outcome, hintCount: hintCount, failureReason: failureReason);
    _results.saveDraft();
  }

  /// The last exercise is done: the report, while the lesson goes out ([recorded]).
  void finish() {
    if (!_active) return;
    _active = false;
    _showReport = true;
    unawaited(LemmaAudioService.stop());
    if (_auth.currentUser != null && _tracking.hasAnswers) {
      _recording = _results.record();
      _tellAnswersKept();
    }
    _notify();
  }

  /// Leaves the running lesson: with [save] what was answered goes out (true when the API has
  /// it), without it the lesson and its draft are dropped.
  Future<bool> leave({required bool save}) {
    if (!_active) return Future.value(false);
    final recording = save && _auth.currentUser != null && _tracking.hasAnswers ? _results.record() : null;
    _recording = recording;
    if (recording != null) _tellAnswersKept();
    _close();
    return recording ?? Future.value(false);
  }

  /// The user or the language pair changed under a running lesson: what was answered goes to the
  /// outbox, and the lesson closes.
  void abandon() {
    if (!onScreen) return;
    if (_active) {
      _results.keepAnswers();
      _tellAnswersKept();
    }
    _close();
  }

  /// Before [_close], which clears the answers.
  void _tellAnswersKept() {
    final tell = onAnswersKept;
    final answered = {for (final answer in symbolAnswers) answer.symbolKey};
    if (tell == null || answered.isEmpty || _kind == SymbolLessonKind.practice) return;
    final isNew = _kind == SymbolLessonKind.learn;
    unawaited(tell(learned: isNew ? answered : const {}, reviewed: isNew ? const {} : answered)
        .catchError((Object _) {})); // trouble there never reaches the lesson
  }

  /// Done on the report.
  void closeReport() {
    if (!_showReport) return;
    _close();
  }

  void _close() {
    unawaited(LemmaAudioService.stop());
    _active = false;
    _showReport = false;
    _exercises = const [];
    _index = 0;
    _kind = null;
    _tracking.clearPerformance();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tracking.removeListener(_notify);
    _tracking.dispose();
    super.dispose();
  }
}
