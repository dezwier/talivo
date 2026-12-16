import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';

/// Represents a single exercise in the learning system
class Exercise {
  final String id;
  final ExerciseType type;
  final Map<String, dynamic> concept; // Original concept data
  final Map<String, dynamic>? exerciseData; // Type-specific data

  /// The theory card of a theory exercise ([ExerciseType.isTheory]); null for a word exercise.
  /// A theory exercise has no concept: its [concept] is empty.
  final TheoryCard? theoryCard;

  const Exercise({
    required this.id,
    required this.type,
    required this.concept,
    this.exerciseData,
    this.theoryCard,
  });

  /// An exercise on theory card [card]: its discovery or its question.
  Exercise.theory(TheoryCard card, {required bool question})
      : id = question ? 'theory-question-${card.id}' : 'theory-discovery-${card.id}',
        type = question ? ExerciseType.theoryQuestion : ExerciseType.theoryDiscovery,
        concept = const <String, dynamic>{},
        exerciseData = null,
        theoryCard = card;

  /// A theory exercise: it has a [theoryCard] and no concept.
  bool get isTheory => theoryCard != null;

  /// An exercise as `POST /lessons/generate-exercises` returns it; an unknown
  /// type falls back to discovery, as does a theory type (those come with a card, never from the API).
  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
        id: json['id'] as String,
        type: ExerciseType.values.firstWhere(
          (e) => !e.isTheory && e.apiValue == json['type'],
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
    );
  }
}
