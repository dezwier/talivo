import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// User-visible hint when learn is not [LearnCardAvailability.available].
String learnCardDisabledMessage(
  AppLocalizations l10n,
  LearnCardAvailability availability,
) {
  switch (availability) {
    case LearnCardAvailability.available:
      return '';
    case LearnCardAvailability.noLearningLanguage:
      return l10n.dictionaryLongPressLearnSetLanguage;
    case LearnCardAvailability.noLemmaForLanguage:
      return l10n.dictionaryLongPressLearnNoLemma;
    case LearnCardAvailability.alreadyLearning:
      return l10n.dictionaryLongPressLearnAlreadyLearning;
  }
}
