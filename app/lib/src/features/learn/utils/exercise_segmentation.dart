import 'package:characters/characters.dart';

enum ExerciseSegmentationMode { word, grapheme }

class ExerciseSegmentationResult {
  final List<String> units;
  final ExerciseSegmentationMode mode;

  const ExerciseSegmentationResult({
    required this.units,
    required this.mode,
  });
}

ExerciseSegmentationResult segmentForScaffold(String phrase) {
  final trimmed = phrase.trim();
  if (trimmed.isEmpty) {
    return const ExerciseSegmentationResult(
      units: <String>[],
      mode: ExerciseSegmentationMode.word,
    );
  }

  final words = trimmed
      .split(RegExp(r'\s+'))
      .map((word) => word.trim())
      .where((word) => word.isNotEmpty)
      .toList();

  if (words.length >= 2) {
    return ExerciseSegmentationResult(
      units: words,
      mode: ExerciseSegmentationMode.word,
    );
  }

  final graphemes =
      trimmed.characters.where((unit) => unit.trim().isNotEmpty).toList();

  return ExerciseSegmentationResult(
    units: graphemes,
    mode: ExerciseSegmentationMode.grapheme,
  );
}
