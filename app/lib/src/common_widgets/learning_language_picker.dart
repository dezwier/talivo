import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/learning_language_fan.dart';
import 'package:archipelago/src/common_widgets/learning_language_sheet.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// The signed-in user's learning-language picker (the bottom bar's language item), and picking a
/// language changes it. With [anchor] (the flag's rect) the learning languages fan out above it
/// ([showLearningLanguageFan]) and "All languages" opens the sheet; without, the sheet at once,
/// with the same languages as the flag in the wide top bar.
/// While the picker is open or a picked language is being saved, another tap does nothing.
Future<void> showLearningLanguagePicker(BuildContext context, {Rect? anchor}) async {
  if (_pickerBusy) return;
  final auth = context.read<AuthProvider>();
  final languages = context.read<LanguagesProvider>().languages;
  if (languages.isEmpty) return;
  _pickerBusy = true;
  try {
    final current = auth.currentUser?.langLearning;
    final sortMetrics = context.read<LanguageActivityProvider>().sortMetrics;
    String? code;
    if (anchor != null) {
      code = await showLearningLanguageFan(
        context,
        anchor: anchor,
        languages: fanLanguages(context, languages, current, sortMetrics),
        selectedCode: current,
      );
      if (!context.mounted) return;
    }
    if (anchor == null || code == LearningLanguageFan.allLanguages) {
      code = await showLearningLanguageSheet(
        context,
        languages: languages,
        selectedCode: current,
        sortMetrics: sortMetrics,
      );
    }
    if (code == null || code == current || !context.mounted) return;
    await applyLearningLanguage(context, code);
  } finally {
    _pickerBusy = false;
  }
}

bool _pickerBusy = false;

/// The fan's languages, nearest the flag first: the current one, then the others learned (most
/// learned first, as the sheet's "learning" section), [max] in all.
List<Language> fanLanguages(
  BuildContext context,
  List<Language> languages,
  String? current,
  Map<String, LanguageLearningSortMetrics>? sortMetrics, {
  int max = 5,
}) {
  final learned = buildLearningLanguageOrderedItems(
    languages: languages,
    sortMetrics: sortMetrics ?? const {},
    displayName: (l) => getLanguageDisplayName(context, l),
  ).takeWhile((item) => item is! LearningLanguageSectionHeader || item.section == LanguageMenuSection.learning);
  final out = <Language>[
    ...languages.where((l) => l.code == current),
    ...learned.whereType<Language>().where((l) => l.code != current),
  ];
  return out.take(max).toList();
}

/// Makes [code] the signed-in user's learning language; a failure says so in a snackbar.
Future<void> applyLearningLanguage(BuildContext context, String code) async {
  if (code.isEmpty) return;
  final auth = context.read<AuthProvider>();
  final result = await auth.updateUserLanguages(null, code);
  if (!context.mounted || result['success'] == true) return;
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
