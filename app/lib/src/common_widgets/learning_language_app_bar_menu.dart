import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/compact_language_dropdown.dart';
import 'package:archipelago/src/common_widgets/learning_language_picker.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Learning-language picker for the wide home top bar (the narrow shell has it in the bottom bar).
class LearningLanguageAppBarMenu extends StatefulWidget {
  const LearningLanguageAppBarMenu({super.key});

  @override
  State<LearningLanguageAppBarMenu> createState() =>
      _LearningLanguageAppBarMenuState();
}

class _LearningLanguageAppBarMenuState extends State<LearningLanguageAppBarMenu> {
  bool _isUpdating = false;

  Future<void> _onLanguageSelected(String? code) async {
    if (code == null || code.isEmpty) return;
    setState(() => _isUpdating = true);
    try {
      await applyLearningLanguage(context, code);
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final languagesProvider = context.watch<LanguagesProvider>();
    final activityProvider = context.watch<LanguageActivityProvider>();
    final languages = languagesProvider.languages;

    if (languages.isEmpty) {
      return const SizedBox.shrink();
    }

    return CompactLanguageDropdown(
      selectedLanguageCode: auth.currentUser?.langLearning,
      languages: languages,
      onSelected: _onLanguageSelected,
      isLoading: _isUpdating || languagesProvider.isLoading,
      tooltip: AppLocalizations.of(context)!.settingsLanguageLabelLearning,
      showLanguageName: false,
      languageNameMaxWidth: 0,
      showTrailingChevron: false,
      triggerFlagSize: 22,
      triggerPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      sortMetrics: activityProvider.sortMetrics,
    );
  }
}
