import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_flip_tile.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';

/// Two compact turnable tiles per row, all cells as tall as the tallest one.
/// Used by the discovery summary and the lesson report.
class DiscoverySummaryTileGrid extends StatelessWidget {
  const DiscoverySummaryTileGrid({
    super.key,
    required this.items,
    this.nativeLanguage,
    this.learningLanguage,
  });

  final List<PairedDictionaryItem> items;
  final String? nativeLanguage;
  final String? learningLanguage;

  static const double crossAxisSpacing = 12.0;
  static const double mainAxisSpacing = 16.0;
  static const double _tileHeightSafetyMargin = 8.0;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellW = math.max(
          1.0,
          (constraints.maxWidth - crossAxisSpacing) / 2,
        );
        final fontSizingContext = learningFontSizingContextFromSessionCodes(
          sessionLearningLanguageCode: learningLanguage,
          sessionNativeLanguageCode: nativeLanguage,
        );
        var maxTileHeight = 0.0;
        for (final item in items) {
          maxTileHeight = math.max(
            maxTileHeight,
            DiscoverySummaryFlipTile.intrinsicTileHeightForCellWidth(
              context,
              cellW,
              item: item,
              nativeLanguage: nativeLanguage,
              learningLanguage: learningLanguage,
              learningFontSizingContext: fontSizingContext,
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
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: crossAxisSpacing,
            mainAxisSpacing: mainAxisSpacing,
            childAspectRatio: aspect,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return DiscoverySummaryFlipTile(
              key: ValueKey<int>(item.conceptId),
              item: item,
              nativeLanguage: nativeLanguage,
              learningLanguage: learningLanguage,
              learningFontSizingContext: fontSizingContext,
            );
          },
        );
      },
    );
  }
}
