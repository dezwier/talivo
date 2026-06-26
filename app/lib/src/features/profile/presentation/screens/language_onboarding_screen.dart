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
    if (_native == null) {
      final enList = languages.where((l) => l.code == 'en').toList();
      _native = enList.isEmpty ? languages.first : enList.first;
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

  Future<void> _retryLoadLanguages() async {
    await Provider.of<LanguagesProvider>(context, listen: false)
        .refresh(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    final languagesProvider = context.watch<LanguagesProvider>();
    final activityProvider = context.watch<LanguageActivityProvider>();
    final languages = languagesProvider.languages;
    final isSaving = auth.isLoading;
    final isCatalogLoading = languagesProvider.isLoading && languages.isEmpty;
    final catalogUnavailable = !isCatalogLoading && languages.isEmpty;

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
                  if (isCatalogLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 44),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (catalogUnavailable)
                    _LanguageCatalogUnavailable(
                      message: languagesProvider.errorMessage == null
                          ? 'No languages are available right now. Please try again.'
                          : l10n.offlineReconnectAndRetry,
                      retryLabel: l10n.commonRetry,
                      onRetry: _retryLoadLanguages,
                      isLoading: languagesProvider.isLoading,
                    )
                  else ...[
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
                      isLoading: isSaving,
                    ),
                    const SizedBox(height: 30),
                    AuthLanguageDropdown(
                      label: l10n.authLanguageOnboardingLearningQuestion,
                      hint: l10n.authSelectLearningLanguage,
                      value: _learning,
                      onChanged: (lang) => setState(() => _learning = lang),
                      languages: languages,
                      isLoading: isSaving,
                      sortMetrics: activityProvider.sortMetrics,
                    ),
                    const SizedBox(height: 48),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed:
                            !isSaving && _canSubmit ? _onContinue : null,
                        child: isSaving
                            ? SizedBox(
                                height: 24,
                                width: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color:
                                      Theme.of(context).colorScheme.onPrimary,
                                ),
                              )
                            : Text(l10n.commonContinueButton),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguageCatalogUnavailable extends StatelessWidget {
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final bool isLoading;

  const _LanguageCatalogUnavailable({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              color: scheme.onErrorContainer,
              size: 32,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: isLoading ? null : onRetry,
              icon: isLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}
