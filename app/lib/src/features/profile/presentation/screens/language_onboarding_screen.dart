import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_language_dropdown.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/onboarding/language_pair_hero.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Full-screen first-login step: native + learning language before using the app.
class LanguageOnboardingScreen extends StatefulWidget {
  const LanguageOnboardingScreen({super.key});

  @override
  State<LanguageOnboardingScreen> createState() =>
      _LanguageOnboardingScreenState();
}

class _LanguageOnboardingScreenState extends State<LanguageOnboardingScreen> {
  Language? _native;
  Language? _learning;
  LanguagesProvider? _languagesProvider;
  final _nativeDropdownKey = GlobalKey();
  final _learningDropdownKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _applyLanguages(_languagesProvider!.languages);
    _languagesProvider!.addListener(_onLanguagesChanged);
  }

  void _onLanguagesChanged() {
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    setState(() => _applyLanguages(languages));
  }

  void _applyLanguages(List<Language> languages) {
    if (languages.isEmpty) return;
    if (_native == null) {
      final enList = languages.where((l) => l.code == 'en').toList();
      _native = enList.isEmpty
          ? languages.firstWhere((l) => l.canBeNative, orElse: () => languages.first)
          : enList.first;
    }
    if (_learning != null &&
        _native != null &&
        !_native!.canPairWith(_learning!)) {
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
    return _native!.canPairWith(_learning!);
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
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.6);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(
                    offset: Offset(0, (1 - t) * 24),
                    child: child,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Image.asset(
                        'assets/images/app_logo_mark_transparant.png',
                        height: 52,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.authLanguageOnboardingWelcome.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.authLanguageOnboardingTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.authLanguageOnboardingSubtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: muted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 28),
                    LanguagePairHero(
                      native: _native,
                      learning: _learning,
                      onNativeTap: () => openAuthLanguageDropdown(_nativeDropdownKey),
                      onLearningTap: () => openAuthLanguageDropdown(_learningDropdownKey),
                    ),
                    const SizedBox(height: 32),
                    AuthLanguageDropdown(
                      key: _nativeDropdownKey,
                      label: l10n.authLanguageOnboardingNativeQuestion,
                      hint: l10n.authSelectNativeLanguage,
                      value: _native,
                      onChanged: (lang) {
                        if (lang == null) return;
                        setState(() {
                          _native = lang;
                          final learning = _learning;
                          if (learning != null && !lang.canPairWith(learning)) {
                            _learning = null;
                          }
                        });
                      },
                      languages: [for (final l in languages) if (l.canBeNative) l],
                      isLoading: isLoading,
                    ),
                    const SizedBox(height: 22),
                    AuthLanguageDropdown(
                      key: _learningDropdownKey,
                      label: l10n.authLanguageOnboardingLearningQuestion,
                      hint: l10n.authSelectLearningLanguage,
                      value: _learning,
                      onChanged: (lang) => setState(() => _learning = lang),
                      // Not the native language, nor a variant of it.
                      languages: languagesPairableWith(languages, _native?.code),
                      isLoading: isLoading,
                      sortMetrics: activityProvider.sortMetrics,
                    ),
                    const SizedBox(height: 36),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed:
                            !isLoading && _canSubmit ? _onContinue : null,
                        child: isLoading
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
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
