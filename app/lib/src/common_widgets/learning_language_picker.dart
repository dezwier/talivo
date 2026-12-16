import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/compact_language_dropdown.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// The learning-language menu ([learningLanguageMenuEntries]) at [anchor] (global coordinates; a
/// bottom bar item opens it upwards): the code picked, or null when dismissed.
Future<String?> showLearningLanguageMenu(
  BuildContext context, {
  required Rect anchor,
  required List<Language> languages,
  String? selectedCode,
  Map<String, LanguageLearningSortMetrics>? sortMetrics,
}) {
  final orderedItems = buildLearningLanguageOrderedItems(
    languages: languages,
    sortMetrics: sortMetrics,
    displayName: (l) => getLanguageDisplayName(context, l),
  );
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final local = Rect.fromPoints(overlay.globalToLocal(anchor.topLeft), overlay.globalToLocal(anchor.bottomRight));
  return showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(local, Offset.zero & overlay.size),
    constraints: const BoxConstraints(minWidth: 220),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    items: learningLanguageMenuEntries(context, orderedItems: orderedItems, selectedLanguageCode: selectedCode),
  );
}

/// The signed-in user's learning-language picker at [anchor] (the bottom bar's language item):
/// the same menu as the flag in the wide top bar, and picking a language changes it.
/// While the menu is open or a picked language is being saved, another tap does nothing.
Future<void> showLearningLanguagePicker(BuildContext context, {required Rect anchor}) async {
  if (_pickerBusy) return;
  final auth = context.read<AuthProvider>();
  final languages = context.read<LanguagesProvider>().languages;
  if (languages.isEmpty) return;
  _pickerBusy = true;
  try {
    final current = auth.currentUser?.langLearning;
    final code = await showLearningLanguageMenu(
      context,
      anchor: anchor,
      languages: languages,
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
