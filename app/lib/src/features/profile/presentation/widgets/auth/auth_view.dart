import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/data/oauth_web_stub.dart' if (dart.library.html) 'package:archipelago/src/features/profile/data/oauth_web_impl.dart' as oauth_web;
import 'package:archipelago/src/features/profile/presentation/widgets/auth/login_form.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

typedef OnRegisterCallback = Future<void> Function(
  String username,
  String email,
  String password,
  String nativeLanguage,
  String? learningLanguage,
);

class AuthView extends StatefulWidget {
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool isLoading;
  final VoidCallback onLogin;
  final VoidCallback? onForgotPassword;
  /// Optional [nativeLanguage] and [learningLanguage] when signing up; [loginOnly] true when from Sign-in tab (do not register).
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  /// Web only: GIS button to show instead of the regular Google button. When set, [onWebGoogleSignInWithToken] is used.
  final Widget? googleSignInButton;
  /// Web only: called when user completes Google sign-in via the GIS button. [loginOnly] true on Sign-in tab.
  final void Function(String idToken, {String? nativeLanguage, String? learningLanguage, bool loginOnly})? onWebGoogleSignInWithToken;
  final OnRegisterCallback? onRegister;
  final void Function(String message)? onShowError;

  const AuthView({
    super.key,
    required this.usernameController,
    required this.passwordController,
    required this.isLoading,
    required this.onLogin,
    this.onForgotPassword,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    this.onWebGoogleSignInWithToken,
    this.onRegister,
    this.onShowError,
  });

  @override
  State<AuthView> createState() => AuthViewState();
}

class AuthViewState extends State<AuthView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  LanguagesProvider? _languagesProvider;

  // Sign-up form state (Option B: self-contained)
  final _registerUsernameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  List<Language> _languages = [];
  Language? _selectedNativeLanguage;
  Language? _selectedLearningLanguage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(_languagesProvider!);
    _languagesProvider!.addListener(_onLanguagesChanged);
    if (widget.googleSignInButton != null && widget.onWebGoogleSignInWithToken != null) {
      oauth_web.setPendingWebGoogleSignIn((result) {
        if (!mounted) return;
        if (_tabController.index == 0) {
          widget.onWebGoogleSignInWithToken!(result.idToken, loginOnly: true);
        } else {
          widget.onWebGoogleSignInWithToken!(
            result.idToken,
            nativeLanguage: _selectedNativeLanguage?.code,
            learningLanguage: _selectedLearningLanguage?.code,
            loginOnly: false,
          );
        }
      });
    }
  }

  void _onLanguagesChanged() {
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
  }

  void _loadLanguages(LanguagesProvider provider) {
    final languages = provider.languages;
    if (mounted) {
      setState(() {
        _languages = languages;
        if (_selectedNativeLanguage == null && languages.isNotEmpty) {
          final enList = languages.where((l) => l.code == 'en').toList();
          _selectedNativeLanguage = enList.isEmpty ? languages.first : enList.first;
        }
      });
    }
  }

  bool get _signUpLanguagesSelected =>
      _selectedNativeLanguage != null && _selectedLearningLanguage != null;

  String _signUpLanguagesError(BuildContext context) =>
      AppLocalizations.of(context)!.authSelectNativeAndLearningLanguage;

  /// Switch to the Sign up tab (e.g. when user is told to register from Sign-in tab).
  void switchToSignUpTab() {
    _tabController.animateTo(1);
  }

  Future<void> _handleSignUpWithGoogle({
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    if (!_signUpLanguagesSelected) {
      widget.onShowError?.call(_signUpLanguagesError(context));
      return;
    }
    await widget.onSignInWithGoogle?.call(
      nativeLanguage: _selectedNativeLanguage!.code,
      learningLanguage: _selectedLearningLanguage?.code,
      loginOnly: false,
    );
  }

  Future<void> _handleSignUpWithApple({
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    if (!_signUpLanguagesSelected) {
      widget.onShowError?.call(_signUpLanguagesError(context));
      return;
    }
    await widget.onSignInWithApple?.call(
      nativeLanguage: _selectedNativeLanguage!.code,
      learningLanguage: _selectedLearningLanguage?.code,
      loginOnly: false,
    );
  }

  @override
  void dispose() {
    if (widget.googleSignInButton != null) {
      oauth_web.setPendingWebGoogleSignIn(null);
    }
    _languagesProvider?.removeListener(_onLanguagesChanged);
    _tabController.dispose();
    _registerUsernameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    super.dispose();
  }

  void _quickLogin(String email, String password) {
    widget.usernameController.text = email;
    widget.passwordController.text = password;
    widget.onLogin();
  }

  Widget _buildQuickLoginButton(BuildContext context, String email, String password) {
    return OutlinedButton(
      onPressed: widget.isLoading ? null : () => _quickLogin(email, password),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        side: BorderSide(
          color: Theme.of(context).colorScheme.primary.withOpacity(0.5),
        ),
      ),
      child: Text(
        email,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Future<void> _handleRegister() async {
    if (!_signUpLanguagesSelected) {
      widget.onShowError?.call(_signUpLanguagesError(context));
      return;
    }
    final username = _registerUsernameController.text.trim();
    final email = _registerEmailController.text.trim();
    final password = _registerPasswordController.text;

    if (username.isEmpty || email.isEmpty || password.isEmpty) {
      return; // Caller shows error via onRegister result
    }
    if (password.length < 6) {
      return;
    }

    await widget.onRegister?.call(
      username,
      email,
      password,
      _selectedNativeLanguage!.code,
      _selectedLearningLanguage?.code,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              TabBar(
                controller: _tabController,
                tabs: [
                  Tab(text: AppLocalizations.of(context)!.authSignIn),
                  Tab(text: AppLocalizations.of(context)!.authSignUp),
                ],
                labelStyle: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _SignInTab(
                      usernameController: widget.usernameController,
                      passwordController: widget.passwordController,
                      isLoading: widget.isLoading,
                      onLogin: widget.onLogin,
                      onForgotPassword: widget.onForgotPassword,
                      onSignInWithGoogle: widget.onSignInWithGoogle,
                      onSignInWithApple: widget.onSignInWithApple,
                      googleSignInButton: widget.googleSignInButton,
                      buildQuickLoginButton: _buildQuickLoginButton,
                      onSwitchToSignUp: switchToSignUpTab,
                    ),
                    _SignUpTab(
                      registerUsernameController: _registerUsernameController,
                      registerEmailController: _registerEmailController,
                      registerPasswordController: _registerPasswordController,
                      languages: _languages,
                      selectedNativeLanguage: _selectedNativeLanguage,
                      selectedLearningLanguage: _selectedLearningLanguage,
                      isLoading: widget.isLoading,
                      onRegister: _handleRegister,
                      onSignInWithGoogle: _handleSignUpWithGoogle,
                      onSignInWithApple: _handleSignUpWithApple,
                      googleSignInButton: widget.googleSignInButton,
                      onNativeLanguageChanged: (lang) {
                        setState(() {
                          _selectedNativeLanguage = lang;
                          if (_selectedLearningLanguage?.code == lang.code) {
                            _selectedLearningLanguage = null;
                          }
                        });
                      },
                      onLearningLanguageChanged: (lang) =>
                        setState(() => _selectedLearningLanguage = lang),
                      onSwitchToSignIn: () => _tabController.animateTo(0),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignInTab extends StatelessWidget {
  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool isLoading;
  final VoidCallback onLogin;
  final VoidCallback? onForgotPassword;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  final Widget? googleSignInButton;
  final Widget Function(BuildContext context, String username, String password)
      buildQuickLoginButton;
  final VoidCallback onSwitchToSignUp;

  const _SignInTab({
    required this.usernameController,
    required this.passwordController,
    required this.isLoading,
    required this.onLogin,
    this.onForgotPassword,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    required this.buildQuickLoginButton,
    required this.onSwitchToSignUp,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.authWelcomeBack,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: LoginForm(
                usernameController: usernameController,
                passwordController: passwordController,
                isLoading: isLoading,
                onLogin: onLogin,
                onForgotPassword: onForgotPassword,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.5))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  AppLocalizations.of(context)!.authOrContinueWith,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                      ),
                ),
              ),
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.5))),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (googleSignInButton != null)
                Expanded(child: googleSignInButton!)
              else if (onSignInWithGoogle != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : () async => await onSignInWithGoogle!(loginOnly: true),
                    icon: Icon(Icons.g_mobiledata,
                        size: 20, color: Theme.of(context).colorScheme.onSurface),
                    label: const Text('Google'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      side: BorderSide(
                          color: Theme.of(context).colorScheme.outline.withOpacity(0.5)),
                    ),
                  ),
                ),
              if (onSignInWithGoogle != null || googleSignInButton != null) const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isLoading || onSignInWithApple == null
                      ? null
                      : () async => await onSignInWithApple!(loginOnly: true),
                  icon: Icon(Icons.apple,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5)),
                  label: Text(
                    'Apple',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.3)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: onSwitchToSignUp,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                AppLocalizations.of(context)!.authDontHaveAccountHeadToSignUp,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                    ),
              ),
            ),
          ),
          if (kDebugMode) ...[
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.authDebugQuickLogin,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                buildQuickLoginButton(context, 'seetheworldfromabike@gmail.com', 'qwerty'),
                buildQuickLoginButton(context, 'dewaele.desire@gmail.com', 'Jptolboom23'),
              ],
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _SignUpTab extends StatelessWidget {
  final TextEditingController registerUsernameController;
  final TextEditingController registerEmailController;
  final TextEditingController registerPasswordController;
  final List<Language> languages;
  final Language? selectedNativeLanguage;
  final Language? selectedLearningLanguage;
  final bool isLoading;
  final Future<void> Function() onRegister;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithGoogle;
  final Future<void> Function({String? nativeLanguage, String? learningLanguage, bool loginOnly})? onSignInWithApple;
  final Widget? googleSignInButton;
  final ValueChanged<Language> onNativeLanguageChanged;
  final ValueChanged<Language?> onLearningLanguageChanged;
  final VoidCallback onSwitchToSignIn;

  const _SignUpTab({
    required this.registerUsernameController,
    required this.registerEmailController,
    required this.registerPasswordController,
    required this.languages,
    required this.selectedNativeLanguage,
    required this.selectedLearningLanguage,
    required this.isLoading,
    required this.onRegister,
    this.onSignInWithGoogle,
    this.onSignInWithApple,
    this.googleSignInButton,
    required this.onNativeLanguageChanged,
    required this.onLearningLanguageChanged,
    required this.onSwitchToSignIn,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.authCreateAnAccount,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildLanguageDropdown(
                  context,
                  label: AppLocalizations.of(context)!.settingsNativeLanguage,
                  hint: AppLocalizations.of(context)!.authSelectNativeLanguage,
                  value: selectedNativeLanguage,
                  onChanged: (lang) {
                    if (lang != null) onNativeLanguageChanged(lang);
                  },
                  languages: languages,
                  isLoading: isLoading,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildLanguageDropdown(
                  context,
                  label: AppLocalizations.of(context)!.settingsLearningLanguage,
                  hint: AppLocalizations.of(context)!.authSelectLearningLanguage,
                  value: selectedLearningLanguage,
                  onChanged: (lang) => onLearningLanguageChanged(lang),
                  languages: languages,
                  isLoading: isLoading,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: _buildRegisterForm(context),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.5))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  AppLocalizations.of(context)!.authOrContinueWith,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                      ),
                ),
              ),
              Expanded(
                  child:
                      Divider(color: Theme.of(context).colorScheme.outline.withOpacity(0.5))),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (googleSignInButton != null)
                Expanded(child: googleSignInButton!)
              else if (onSignInWithGoogle != null)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : () async => await onSignInWithGoogle!(),
                    icon: Icon(Icons.g_mobiledata,
                        size: 20, color: Theme.of(context).colorScheme.onSurface),
                    label: const Text('Google'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      side: BorderSide(
                          color: Theme.of(context).colorScheme.outline.withOpacity(0.5)),
                    ),
                  ),
                ),
              if (onSignInWithGoogle != null || googleSignInButton != null) const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isLoading || onSignInWithApple == null
                      ? null
                      : () async => await onSignInWithApple!(),
                  icon: Icon(Icons.apple,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5)),
                  label: Text(
                    'Apple',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    side: BorderSide(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.3)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: onSwitchToSignIn,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                AppLocalizations.of(context)!.authAlreadyHaveAccountHeadToSignIn,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                    ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildLanguageDropdown(
    BuildContext context, {
    required String label,
    required String hint,
    required Language? value,
    required ValueChanged<Language?> onChanged,
    required List<Language> languages,
    required bool isLoading,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final softBorderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: softBorderSide,
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.primary, width: 2),
    );
    final sortedLanguages = [...languages]
      ..sort((a, b) => getLanguageDisplayName(context, a).compareTo(getLanguageDisplayName(context, b)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<Language?>(
          value: value,
          decoration: InputDecoration(
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          hint: Text(hint),
          isExpanded: true,
          isDense: true,
          items: [
            DropdownMenuItem<Language?>(
              value: null,
              child: Text(
                hint,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                ),
              ),
            ),
            ...sortedLanguages.map(
              (lang) => DropdownMenuItem<Language?>(
                value: lang,
                child: Row(
                  children: [
                    LanguageFlagWidget(languageCode: lang.code, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(getLanguageDisplayName(context, lang)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          onChanged: isLoading ? null : onChanged,
        ),
      ],
    );
  }

  Widget _buildRegisterForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final softBorderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: softBorderSide,
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.primary, width: 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: registerUsernameController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.profileUsernameLabel,
            hintText: AppLocalizations.of(context)!.authChooseUsername,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.person_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: registerEmailController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authEmailLabel,
            hintText: AppLocalizations.of(context)!.authEnterEmail,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.email_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          keyboardType: TextInputType.emailAddress,
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: registerPasswordController,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.authPasswordLabel,
            hintText: AppLocalizations.of(context)!.authPasswordCreateHint,
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: Icon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          obscureText: true,
          enabled: !isLoading,
          style: Theme.of(context).textTheme.bodyLarge,
          onSubmitted: (_) => onRegister(),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 42,
          child: ElevatedButton(
            onPressed: isLoading ? null : onRegister,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            child: isLoading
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
