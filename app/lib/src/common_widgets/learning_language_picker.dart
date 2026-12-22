import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/learning_language_popup.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/first_learner_notice.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// The signed-in user's learning-language picker (the bottom bar's language item): every
/// language as a flag in a panel that grows out of the flag ([anchor], its rect on
/// screen), and picking one changes it. While the picker is open or a picked language is being
/// saved, another tap does nothing.
Future<void> showLearningLanguagePicker(BuildContext context, {Rect? anchor}) async {
  if (_pickerBusy) return;
  final auth = context.read<AuthProvider>();
  final languages = context.read<LanguagesProvider>().languages;
  if (languages.isEmpty) return;
  _pickerBusy = true;
  try {
    final current = auth.currentUser?.langLearning;
    final code = await showLearningLanguagePopup(
      context,
      anchor: anchor,
      // Not the native language, nor a variant of it.
      languages: languagesPairableWith(
        languages,
        auth.currentUser?.langNative,
        keep: current,
      ),
      selectedCode: current,
      sortMetrics: context.read<LanguageActivityProvider>().sortMetrics,
    );
    if (code == null || code == current || !context.mounted) return;
    await applyLearningLanguage(context, code);
  } finally {
    _pickerBusy = false;
  }
}

bool _pickerBusy = false;

/// Makes [code] the signed-in user's learning language; a failure says so in a snackbar.
Future<void> applyLearningLanguage(BuildContext context, String code) async {
  if (code.isEmpty) return;
  final auth = context.read<AuthProvider>();
  final result = await auth.updateUserLanguages(null, code);
  if (!context.mounted) return;
  if (result['success'] == true) {
    FirstLearnerNotice.languageChosen(context, code);
    return;
  }
  final l10n = AppLocalizations.of(context)!;
  AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateLanguages);
}

/// The bottom bar's label for learning language [code]: its name, else its code, else the
/// "learning language" label while none is set.
String learningLanguageLabel(BuildContext context, List<Language> languages, String? code) {
  final wanted = code?.trim().toLowerCase() ?? '';
  if (wanted.isEmpty) return AppLocalizations.of(context)!.settingsLanguageLabelLearning;
  for (final language in languages) {
    if (language.code == wanted) return getLanguageDisplayName(context, language);
  }
  return wanted.toUpperCase();
}

/// [learningLanguageLabel] without the variant in brackets ("Arabic (Egyptian)" is
/// "Arabic"), for the bottom bar, where the flag shows the variant.
String learningLanguageShortLabel(BuildContext context, List<Language> languages, String? code) {
  final full = learningLanguageLabel(context, languages, code);
  final bracket = full.indexOf(' (');
  return bracket > 0 ? full.substring(0, bracket) : full;
}
