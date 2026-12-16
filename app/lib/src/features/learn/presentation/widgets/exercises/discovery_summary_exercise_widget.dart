import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_tile_grid.dart';

/// Discovery summary: up to four compact turnable tiles (2×2).
class DiscoverySummaryExerciseWidget extends StatelessWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;

  const DiscoverySummaryExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final allConcepts =
        exercise.exerciseData?['all_concepts'] as List<dynamic>?;

    if (allConcepts == null || allConcepts.isEmpty) {
      return const Center(
        child: Text('No concepts available'),
      );
    }

    final items = allConcepts
        .take(4)
        .map((raw) => PairedDictionaryItem.tryFromWorkoutConcept(
              raw as Map<String, dynamic>,
            ))
        .whereType<PairedDictionaryItem>()
        .toList();

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: DiscoverySummaryTileGrid(
          items: items,
          nativeLanguage: nativeLanguage,
          learningLanguage: learningLanguage,
        ),
      ),
    );
  }
}
