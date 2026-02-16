import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/language_button.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

class RegisterScreen extends StatefulWidget {
  final VoidCallback? onRegisterSuccess;

  const RegisterScreen({
    super.key,
    this.onRegisterSuccess,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  bool _isLoading = false;
  List<Language> _languages = [];
  Language? _selectedLanguage;
  Language? _selectedLearningLanguage;

  final _registerUsernameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
    languagesProvider.addListener(_onLanguagesChanged);
  }
  
  void _onLanguagesChanged() {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
  }

  void _loadLanguages(LanguagesProvider languagesProvider) {
    final languages = languagesProvider.languages;
    setState(() {
      _languages = languages;
      if (languages.isNotEmpty && _selectedLanguage == null) {
        _selectedLanguage = languages.first;
      }
    });
  }
  

  Future<void> _handleRegister() async {
    final username = _registerUsernameController.text.trim();
    final email = _registerEmailController.text.trim();
    final password = _registerPasswordController.text;

    if (username.isEmpty ||
        email.isEmpty ||
        password.isEmpty) {
      _showError(AppLocalizations.of(context)!.authPleaseFillAllFields);
      return;
    }

    if (password.length < 6) {
      _showError(AppLocalizations.of(context)!.authPasswordMin6Characters);
      return;
    }

    if (_selectedLanguage == null) {
      _showError(AppLocalizations.of(context)!.authPleaseSelectNativeLanguage);
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.register(
      username,
      email,
      password,
      _selectedLanguage!.code,
      _selectedLearningLanguage?.code,
    );

    setState(() {
      _isLoading = false;
    });

    if (result['success'] == true) {
      widget.onRegisterSuccess?.call();
      Navigator.of(context).pop();
      _showSuccess(result['message'] as String);
    } else {
      _showError(result['message'] as String);
    }
  }

  void _showError(String message) {
    AppSnackbar.showError(context, message);
  }

  void _showSuccess(String message) {
    AppSnackbar.showSuccess(context, message);
  }

  @override
  void dispose() {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    languagesProvider.removeListener(_onLanguagesChanged);
    _registerUsernameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(AppLocalizations.of(context)!.authCreateAccountButton),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Form Card
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(context)
                          .colorScheme
                          .outline
                          .withOpacity(0.2),
                      width: 1,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: _buildRegisterForm(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegisterForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _registerUsernameController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.profileUsernameLabel,
            hintText: AppLocalizations.of(context)!.authChooseUsername,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.person_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          enabled: !_isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _registerEmailController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authEmailLabel,
            hintText: AppLocalizations.of(context)!.authEnterEmail,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.email_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          keyboardType: TextInputType.emailAddress,
          enabled: !_isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _registerPasswordController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authPasswordLabel,
            hintText: AppLocalizations.of(context)!.authCreatePasswordHint,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          obscureText: true,
          enabled: !_isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
          onSubmitted: (_) => _handleRegister(),
        ),
        const SizedBox(height: 16),
        // Native Language
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.settingsNativeLanguage,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            // Language buttons grid - 2 per row
            Column(
              children: [
                for (int i = 0; i < _languages.length; i += 2)
                  Padding(
                    padding: EdgeInsets.only(bottom: i + 2 < _languages.length ? 0 : 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: LanguageButton(
                            language: _languages[i],
                            displayName: getLanguageDisplayName(context, _languages[i]),
                            isSelected: _languages[i].code == _selectedLanguage?.code,
                            onPressed: _isLoading
                                ? null
                                : () {
                                    setState(() {
                                      _selectedLanguage = _languages[i];
                                      // Clear learning language if it's the same as native
                                      if (_selectedLearningLanguage?.code == _languages[i].code) {
                                        _selectedLearningLanguage = null;
                                      }
                                    });
                                  },
                          ),
                        ),
                        if (i + 1 < _languages.length) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: LanguageButton(
                              language: _languages[i + 1],
                              displayName: getLanguageDisplayName(context, _languages[i + 1]),
                              isSelected: _languages[i + 1].code == _selectedLanguage?.code,
                              onPressed: _isLoading
                                  ? null
                                  : () {
                                      setState(() {
                                        _selectedLanguage = _languages[i + 1];
                                        // Clear learning language if it's the same as native
                                        if (_selectedLearningLanguage?.code == _languages[i + 1].code) {
                                          _selectedLearningLanguage = null;
                                        }
                                      });
                                    },
                            ),
                          ),
                        ] else
                          const Spacer(),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        // Learning Language
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.settingsLearningLanguage,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            // Language buttons grid - 2 per row
            Column(
              children: [
                for (int i = 0; i < _languages.length; i += 2)
                  Padding(
                    padding: EdgeInsets.only(bottom: i + 2 < _languages.length ? 4 : 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: LanguageButton(
                            language: _languages[i],
                            displayName: getLanguageDisplayName(context, _languages[i]),
                            isSelected: _languages[i].code == _selectedLearningLanguage?.code,
                            onPressed: _isLoading
                                ? null
                                : () {
                                    setState(() {
                                      _selectedLearningLanguage = _languages[i].code == _selectedLearningLanguage?.code
                                          ? null
                                          : _languages[i];
                                    });
                                  },
                          ),
                        ),
                        if (i + 1 < _languages.length) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: LanguageButton(
                              language: _languages[i + 1],
                              displayName: getLanguageDisplayName(context, _languages[i + 1]),
                              isSelected: _languages[i + 1].code == _selectedLearningLanguage?.code,
                              onPressed: _isLoading
                                  ? null
                                  : () {
                                      setState(() {
                                        _selectedLearningLanguage = _languages[i + 1].code == _selectedLearningLanguage?.code
                                            ? null
                                            : _languages[i + 1];
                                      });
                                    },
                            ),
                          ),
                        ] else
                          const Spacer(),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _handleRegister,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            child: _isLoading
                ? SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  )
                : Text(
                    AppLocalizations.of(context)!.authCreateAccountButton,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                  ),
          ),
        ),
      ],
    );
  }
}

