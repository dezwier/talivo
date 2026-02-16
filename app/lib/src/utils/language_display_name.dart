import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Returns a localized display name for a language. Uses app l10n for known
/// codes (en, nl, lt, es, it, fr, de, ja, jp, pt, ar); otherwise [language].name from the API.
String getLanguageDisplayName(BuildContext context, Language language) {
  final l10n = AppLocalizations.of(context)!;
  switch (language.code.toLowerCase()) {
    case 'en':
      return l10n.appLanguageEnglish;
    case 'nl':
      return l10n.appLanguageDutch;
    case 'lt':
      return l10n.appLanguageLithuanian;
    case 'es':
      return l10n.languageNameEs;
    case 'it':
      return l10n.languageNameIt;
    case 'fr':
      return l10n.languageNameFr;
    case 'de':
      return l10n.languageNameDe;
    case 'ja':
    case 'jp':
      return l10n.languageNameJa;
    case 'pt':
      return l10n.languageNamePt;
    case 'ar':
      return l10n.languageNameAr;
    default:
      return language.name;
  }
}
