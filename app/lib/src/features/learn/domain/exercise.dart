import 'package:archipelago/src/features/learn/domain/exercise_type.dart';

/// Represents a single exercise in the learning system
class Exercise {
  final String id;
  final ExerciseType type;
  final Map<String, dynamic> concept; // Original concept data
  final Map<String, dynamic>? exerciseData; // Type-specific data

  const Exercise({
    required this.id,
    required this.type,
    required this.concept,
    this.exerciseData,
  });

  /// An exercise as `POST /lessons/generate-exercises` returns it; an unknown
  /// type falls back to discovery.
  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
        id: json['id'] as String,
        type: ExerciseType.values.firstWhere(
          (e) => e.apiValue == json['type'],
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
    );
  }
}

