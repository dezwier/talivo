import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

/// Reserved expanded-group key for the favorites block (must not collide with
/// category/CEFR keys).
const kGrammarCatalogFavoritesGroupKey = 'grammar_favorites';

class GrammarCatalogFeatureGroup {
  const GrammarCatalogFeatureGroup({
    required this.key,
    required this.items,
  });

  final String key;
  final List<GrammarCatalogFeature> items;
}

List<GrammarCatalogFeatureGroup> buildGrammarCatalogFeatureGroups(
  List<GrammarCatalogFeature> features,
  GrammarCatalogGroupBy groupBy,
) {
  final Map<String, List<GrammarCatalogFeature>> map = {};
  final List<String> groupOrder = [];

  for (final f in features) {
    final key = groupBy == GrammarCatalogGroupBy.category
        ? grammarCatalogCategoryFromFeatureName(f.name)
        : f.cefr;
    map.putIfAbsent(key, () => <GrammarCatalogFeature>[]);
    map[key]!.add(f);
    if (!groupOrder.contains(key)) {
      groupOrder.add(key);
    }
  }

  if (groupBy == GrammarCatalogGroupBy.category) {
    const orderedCategories = <String>[
      'introduction',
      'phonology',
      'orthography',
      'morphology',
      'syntax',
      'lexicon semantics',
      'discourse',
      'pragmatics',
    ];

    String normalizeCategory(String value) {
      final normalized = value
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[-_]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ');
      switch (normalized) {
        case 'orto':
        case 'ortography':
          return 'orthography';
        case 'morfology':
          return 'morphology';
        case 'lexonsementix':
        case 'lex sem':
        case 'lexsem':
        case 'lexicon semantix':
        case 'lexicon sementics':
        case 'semantix':
          return 'lexicon semantics';
        case 'phono':
          return 'phonology';
        case 'morpho':
          return 'morphology';
        default:
          return normalized;
      }
    }

    final orderIndex = <String, int>{
      for (int i = 0; i < orderedCategories.length; i++) orderedCategories[i]: i,
    };

    groupOrder.sort((a, b) {
      final aIndex = orderIndex[normalizeCategory(a)] ?? 999;
      final bIndex = orderIndex[normalizeCategory(b)] ?? 999;
      if (aIndex != bIndex) return aIndex.compareTo(bIndex);
      return a.compareTo(b);
    });
  }

  return [
    for (final key in groupOrder)
      GrammarCatalogFeatureGroup(key: key, items: map[key] ?? const [])
  ];
}

/// Favorites in the same order as walking [buildGrammarCatalogFeatureGroups].
List<GrammarCatalogFeature> favoriteGrammarCatalogFeaturesInGroupOrder(
  List<GrammarCatalogFeature> features,
  GrammarCatalogGroupBy groupBy,
) {
  final out = <GrammarCatalogFeature>[];
  for (final g in buildGrammarCatalogFeatureGroups(features, groupBy)) {
    for (final f in g.items) {
      if (f.articleFavorite) {
        out.add(f);
      }
    }
  }
  return out;
}

/// Unread feature with the lowest [step]; null if every article is read.
GrammarCatalogFeature? grammarCatalogResumeLearningTrackFeature(
  List<GrammarCatalogFeature> features,
) {
  if (features.isEmpty) return null;

  GrammarCatalogFeature? best;
  for (final f in features) {
    if (f.articleRead) continue;
    if (best == null) {
      best = f;
      continue;
    }
    final fs = f.step;
    final bs = best.step;
    final bool fIsLower;
    if (fs != null && bs != null) {
      fIsLower = fs < bs;
    } else if (fs != null && bs == null) {
      fIsLower = true;
    } else if (fs == null && bs != null) {
      fIsLower = false;
    } else {
      fIsLower = false;
    }
    if (fIsLower) best = f;
  }
  return best;
}

/// Unread articles after the current (lowest-step unread) one are locked.
bool grammarCatalogFeatureIsUpcomingLocked(
  GrammarCatalogFeature feature, {
  required List<GrammarCatalogFeature> progressFeatures,
}) {
  final current = grammarCatalogResumeLearningTrackFeature(progressFeatures);
  if (current == null) return false;
  if (feature.articleRead) return false;
  return feature.id != current.id;
}
