import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

String courseCategoryAccessibleName(
  AppLocalizations l10n,
  String categoryKey,
) {
  final normalized = grammarCatalogNormalizeCategory(categoryKey);
  if (normalized.startsWith('practice')) {
    return l10n.courseCategoryPractice;
  }
  switch (normalized) {
    case 'introduction':
      return l10n.courseCategoryBasics;
    case 'orthography':
      return l10n.courseCategoryLetters;
    case 'phonology':
      return l10n.courseCategorySounds;
    case 'morphology':
      return l10n.courseCategoryWords;
    case 'syntax':
      return l10n.courseCategorySentences;
    case 'lexicon semantics':
      return l10n.courseCategoryMeaning;
    case 'pragmatics':
      return l10n.courseCategoryContext;
    case 'discourse':
      return l10n.courseCategoryConversations;
    default:
      return grammarCatalogToTitleCase(categoryKey);
  }
}
