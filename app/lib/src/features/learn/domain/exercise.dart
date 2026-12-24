import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';

/// Represents a single exercise in the learning system
class Exercise {
  final String id;
  final ExerciseType type;
  final Map<String, dynamic> concept; // Original concept data
  final Map<String, dynamic>? exerciseData; // Type-specific data

  /// The theory card of a theory exercise ([ExerciseType.isTheory]); null for a word exercise.
  /// A theory exercise has no concept: its [concept] is empty.
  final TheoryCard? theoryCard;

  /// What a symbol exercise ([ExerciseType.isSymbol]) is about; null for any other. A symbol
  /// exercise has no concept: its [concept] is empty.
  final SymbolTask? symbolTask;

  const Exercise({
    required this.id,
    required this.type,
    required this.concept,
    this.exerciseData,
    this.theoryCard,
    this.symbolTask,
  });

  /// A [type] exercise on a symbol: its id names the type, the symbol and, for a match, its
  /// direction (a symbol is asked once per kind of exercise in a lesson).
  Exercise.symbol(this.type, SymbolTask task)
      : assert(type.isSymbol),
        id = 'symbol-${type.name}${task.toSound ? '-sound' : ''}-${task.card.key}',
        concept = const <String, dynamic>{},
        exerciseData = null,
        theoryCard = null,
        symbolTask = task;

  /// An exercise on theory card [card]: its discovery or its question.
  Exercise.theory(TheoryCard card, {required bool question})
      : id = question ? 'theory-question-${card.id}' : 'theory-discovery-${card.id}',
        type = question ? ExerciseType.theoryQuestion : ExerciseType.theoryDiscovery,
        concept = const <String, dynamic>{},
        exerciseData = null,
        theoryCard = card,
        symbolTask = null;

  /// A theory exercise: it has a [theoryCard] and no concept.
  bool get isTheory => theoryCard != null;

  /// A symbol exercise: it has a [symbolTask] and no concept.
  bool get isSymbol => symbolTask != null;

  /// An exercise as `POST /lessons/generate-exercises` returns it; an unknown
  /// type falls back to discovery, as does a theory type (those come with a card, never from the API).
  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
        id: json['id'] as String,
        type: ExerciseType.values.firstWhere(
          (e) => !e.isTheory && !e.isSymbol && e.apiValue == json['type'],
          orElse: () => ExerciseType.discovery,
        ),
        concept: json['concept'] as Map<String, dynamic>,
        exerciseData: json['exerciseData'] as Map<String, dynamic>?,
      );

  /// Create a copy with updated fields
  Exercise copyWith({
    String? id,
    ExerciseType? type,
    Map<String, dynamic>? concept,
    Map<String, dynamic>? exerciseData,
  }) {
    return Exercise(
      id: id ?? this.id,
      type: type ?? this.type,
      concept: concept ?? this.concept,
      exerciseData: exerciseData ?? this.exerciseData,
      theoryCard: theoryCard,
      symbolTask: symbolTask,
    );
  }
}
