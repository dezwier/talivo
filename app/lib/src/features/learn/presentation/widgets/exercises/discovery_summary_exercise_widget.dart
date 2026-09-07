import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_flip_tile.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';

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

  static const double _crossAxisSpacing = 12.0;
  static const double _mainAxisSpacing = 16.0;
  static const double _tileHeightSafetyMargin = 8.0;

  @override
  Widget build(BuildContext context) {
    final allConcepts =
        exercise.exerciseData?['all_concepts'] as List<dynamic>?;

    if (allConcepts == null || allConcepts.isEmpty) {
      return const Center(
        child: Text('No concepts available'),
      );
    }

    final conceptsToShow = allConcepts.take(4).toList();

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellW = math.max(
              1.0,
              (constraints.maxWidth - _crossAxisSpacing) / 2,
            );
            final summaryFontSizingContext =
                learningFontSizingContextFromSessionCodes(
              sessionLearningLanguageCode: learningLanguage,
              sessionNativeLanguageCode: nativeLanguage,
            );
            var maxTileHeight = 0.0;
            for (final raw in conceptsToShow) {
              final concept = raw as Map<String, dynamic>;
              final item = PairedDictionaryItem.tryFromWorkoutConcept(concept);
              if (item == null) continue;
              maxTileHeight = math.max(
                maxTileHeight,
                DiscoverySummaryFlipTile.intrinsicTileHeightForCellWidth(
                  context,
                  cellW,
                  item: item,
                  nativeLanguage: nativeLanguage,
                  learningLanguage: learningLanguage,
                  learningFontSizingContext: summaryFontSizingContext,
                ),
              );
            }
            if (maxTileHeight <= 0) {
              maxTileHeight = cellW / 0.64;
            }
            // Guard against tiny runtime differences (font metrics/pixel rounding)
            // between intrinsic estimation and final RenderFlex layout.
            maxTileHeight += _tileHeightSafetyMargin;
            // cross / main = width / height. Do not cap with a low max aspect: that
            // forces extra vertical space when content is short.
            final aspect = (cellW / maxTileHeight).clamp(0.12, 2.0);

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: _crossAxisSpacing,
                mainAxisSpacing: _mainAxisSpacing,
                childAspectRatio: aspect,
              ),
              itemCount: conceptsToShow.length,
              itemBuilder: (context, index) {
                final concept = conceptsToShow[index] as Map<String, dynamic>;
                final item =
                    PairedDictionaryItem.tryFromWorkoutConcept(concept);
                if (item == null) {
                  return const SizedBox.shrink();
                }
                return DiscoverySummaryFlipTile(
                  key: ValueKey<int>(item.conceptId),
                  item: item,
                  nativeLanguage: nativeLanguage,
                  learningLanguage: learningLanguage,
                  learningFontSizingContext: summaryFontSizingContext,
                );
              },
            );
          },
        ),
      ),
    );
  }
}
