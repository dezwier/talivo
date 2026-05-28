import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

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
  });

  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool showCategoryIconOnRows;
  final List<GrammarCatalogFeature> features;
}
