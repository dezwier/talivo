import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_language_dropdown.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Full-screen first-login step: native + learning language before using the app.
class LanguageOnboardingScreen extends StatefulWidget {
  const LanguageOnboardingScreen({super.key});

  @override
  State<LanguageOnboardingScreen> createState() => _LanguageOnboardingScreenState();
}

class _LanguageOnboardingScreenState extends State<LanguageOnboardingScreen> {
  Language? _native;
  Language? _learning;
  LanguagesProvider? _languagesProvider;

  @override
  void initState() {
    super.initState();
    _languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _applyLanguages(_languagesProvider!.languages);
    _languagesProvider!.addListener(_onLanguagesChanged);
  }

  void _onLanguagesChanged() {
    final languages = Provider.of<LanguagesProvider>(context, listen: false).languages;
    setState(() => _applyLanguages(languages));
  }

  void _applyLanguages(List<Language> languages) {
    if (languages.isEmpty) return;
    final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (_native == null) {
      final savedNative =
          languages.where((language) => language.code == user?.langNative);
      final english = languages.where((language) => language.code == 'en');
      _native = savedNative.isNotEmpty
          ? savedNative.first
          : english.isNotEmpty
              ? english.first
              : languages.first;
    }
    if (_learning == null) {
      final savedLearning =
          languages.where((language) => language.code == user?.langLearning);
      if (savedLearning.isNotEmpty) {
        _learning = savedLearning.first;
      }
    }
    if (_learning != null && _native != null && _learning!.code == _native!.code) {
      _learning = null;
    }
  }

  @override
  void dispose() {
    _languagesProvider?.removeListener(_onLanguagesChanged);
    super.dispose();
  }

  bool get _canSubmit {
    if (_native == null || _learning == null) return false;
    return _native!.code != _learning!.code;
  }

  Future<void> _onContinue() async {
    if (!_canSubmit) {
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.authSelectNativeAndLearningLanguage,
      );
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final result = await auth.updateUserLanguages(
      _native!.code,
      _learning!.code,
    );
    if (!mounted) return;
    if (result['success'] != true) {
      AppSnackbar.showError(
        context,
        result['message'] as String? ?? 'Could not save languages.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    final languagesProvider = context.watch<LanguagesProvider>();
    final activityProvider = context.watch<LanguageActivityProvider>();
    final languages = languagesProvider.languages;
    final isLoading = auth.isLoading;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.authLanguageOnboardingTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 58),
                  AuthLanguageDropdown(
                    label: l10n.authLanguageOnboardingNativeQuestion,
                    hint: l10n.authSelectNativeLanguage,
                    value: _native,
                    onChanged: (lang) {
                      if (lang == null) return;
                      setState(() {
                        _native = lang;
                        if (_learning?.code == lang.code) {
                          _learning = null;
                        }
                      });
                    },
                    languages: languages,
                    isLoading: isLoading,
                  ),
                  const SizedBox(height: 30),
                  AuthLanguageDropdown(
                    label: l10n.authLanguageOnboardingLearningQuestion,
                    hint: l10n.authSelectLearningLanguage,
                    value: _learning,
                    onChanged: (lang) => setState(() => _learning = lang),
                    languages: languages,
                    isLoading: isLoading,
                    sortMetrics: activityProvider.sortMetrics,
                  ),
                  const SizedBox(height: 48),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: !isLoading && _canSubmit ? _onContinue : null,
                      child: isLoading
                          ? SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : Text(l10n.commonContinueButton),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
