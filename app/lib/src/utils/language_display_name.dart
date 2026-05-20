import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Returns a localized display name for a language. Uses app l10n for known
/// codes (en, nl, lt, es, it, fr, de, ja, jp, pt, ar); otherwise [language].name from the API.
String getLanguageDisplayName(BuildContext context, Language language) {
  final l10n = AppLocalizations.of(context)!;
  switch (language.code.toLowerCase()) {
    case 'en':
      return l10n.settingsAppLanguageEnglish;
    case 'nl':
      return l10n.settingsAppLanguageDutch;
    case 'lt':
      return l10n.settingsAppLanguageLithuanian;
    case 'es':
      return l10n.langEs;
    case 'it':
      return l10n.langIt;
    case 'fr':
      return l10n.langFr;
    case 'de':
      return l10n.langDe;
    case 'ja':
    case 'jp':
      return l10n.langJa;
    case 'pt':
      return l10n.langPt;
    case 'ar':
      return l10n.langAr;
    case 'tr':
      return l10n.langTr;
    case 'hi':
      return l10n.langHi;
    case 'no':
      return l10n.langNo;
    case 'sv':
      return l10n.langSv;
    case 'fi':
      return l10n.langFi;
    case 'is':
      return l10n.langIs;
    case 'zh':
      return l10n.langZh;
    case 'th':
      return l10n.langTh;
    case 'da':
      return l10n.langDa;
    case 'el':
      return l10n.langEl;
    case 'pl':
      return l10n.langPl;
    case 'uk':
      return l10n.langUk;
    case 'ro':
      return l10n.langRo;
    case 'ev':
      return l10n.langEv;
    case 'eo':
      return l10n.langEo;
    default:
      return language.name;
  }
}
