import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

class LearnMicroArticlesTileData {
  const LearnMicroArticlesTileData({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.showCategoryIconOnRows,
    required this.features,
    this.showReadProgress = true,
    this.inlineCount,
    this.progressReadCount,
    this.progressTotalCount,
  });

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool showCategoryIconOnRows;
  final List<GrammarCatalogFeature> features;
  final bool showReadProgress;

  /// When set, shown inline with [title] instead of a bottom progress count.
  final int? inlineCount;

  /// When set, the bottom progress bar uses these counts instead of [features].
  final int? progressReadCount;
  final int? progressTotalCount;
}
