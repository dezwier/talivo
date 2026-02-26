import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';
import 'package:archipelago/src/features/profile/data/oauth_web_stub.dart' if (dart.library.html) 'package:archipelago/src/features/profile/data/oauth_web_impl.dart' as oauth_web;
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';

/// Result of account settings sheet when user confirms a destructive action.
enum AccountSettingsResult {
  deleteAccount,
  deleteAllData,
}

class AccountSettingsSheet extends StatefulWidget {
  final User currentUser;
  final ThemeMode themeMode;
  final void Function(ThemeMode) onThemeModeChanged;

  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when at top shrinks the sheet.
  final ScrollController? scrollController;

  /// Called when user taps Log out in the Account tab. Caller should pop the sheet then perform logout.
  final VoidCallback? onLogout;

  const AccountSettingsSheet({
    super.key,
    required this.currentUser,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.scrollController,
    this.onLogout,
  });

  @override
  State<AccountSettingsSheet> createState() => _AccountSettingsSheetState();
}

class _AccountSettingsSheetState extends State<AccountSettingsSheet> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  Timer? _usernameCheckTimer;
  bool _isCheckingUsername = false;
  bool? _usernameAvailable;
  String? _usernameError;
  bool _isSaving = false;
  String? _saveError;

  String? _selectedNativeLanguage;
  String? _selectedLearningLanguage;
  /// Pending app UI language; applied only on save. Null means unchanged from provider.
  String? _selectedAppLanguageCode;
  /// Pending theme mode; applied only on save. Null means use widget.themeMode.
  ThemeMode? _pendingThemeMode;
  bool _isUploadingImage = false;
  final ImagePicker _imagePicker = ImagePicker();

  List<String> _linkedProviders = [];
  bool _isLoadingLinked = false;
  bool _isLinkingOrUnlinking = false;

  // Daily quota for account tab (remaining and max per day)
  int? _dailyLimit;
  int? _remainingToday;
  bool _quotaLoading = true;
  bool _quotaRefetchedSinceVisible = false;

  @override
  void initState() {
    super.initState();
    _fullNameController.text = widget.currentUser.fullName ?? '';
    _usernameController.text = widget.currentUser.username;
    _emailController.text = widget.currentUser.email;
    _selectedNativeLanguage = widget.currentUser.langNative;
    _selectedLearningLanguage = widget.currentUser.langLearning;

    _usernameController.addListener(_onUsernameChanged);
    _loadLinkedAccounts();
    _loadDailyQuota();
    _quotaRefetchedSinceVisible = true;
    if (kIsWeb) {
      oauth_web.setPendingWebGoogleSignIn(_onWebGoogleSignInResult);
    }
  }

  void _onWebGoogleSignInResult(GoogleSignInResult result) {
    oauth_web.setPendingWebGoogleSignIn(null);
    if (!mounted) return;
    _linkGoogleWithToken(result.idToken);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final isCurrent = route?.isCurrent ?? false;
    if (isCurrent && !_quotaRefetchedSinceVisible) {
      _quotaRefetchedSinceVisible = true;
      _loadDailyQuota();
    } else if (!isCurrent) {
      _quotaRefetchedSinceVisible = false;
    }
  }

  Future<void> _loadDailyQuota() async {
    setState(() => _quotaLoading = true);
    final result = await ConceptService.getDailyQuota();
    if (mounted) {
      setState(() {
        _quotaLoading = false;
        if (result['success'] == true) {
          final data = result['data'] as Map<String, dynamic>?;
          _dailyLimit = data?['limit'] as int? ?? 5;
          _remainingToday = data?['remaining_today'] as int? ?? 0;
        }
      });
    }
  }

  Future<void> _loadLinkedAccounts() async {
    setState(() => _isLoadingLinked = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final providers = await authProvider.getLinkedAccounts();
    if (mounted) {
      setState(() {
        _linkedProviders = providers;
        _isLoadingLinked = false;
      });
    }
  }

  List<Widget> _buildLinkedAccountsRows(BuildContext context) {
    final bool hasPassword = _linkedProviders.contains('password');
    final bool hasGoogle = _linkedProviders.contains('google');
    final bool hasApple = _linkedProviders.contains('apple');
    final bool canUnlink = _linkedProviders.length > 1;

    final l10n = AppLocalizations.of(context)!;
    return [
      _linkedAccountRow(
        context,
        providerKey: 'password',
        label: l10n.authPasswordLabel,
        isLinked: hasPassword,
        onLink: null, // Password is set via "Change Password" above
        onUnlink: canUnlink && hasPassword ? () => _unlinkProvider(context, 'password') : null,
        isLoading: _isLinkingOrUnlinking,
      ),
      _linkedAccountRow(
        context,
        providerKey: 'google',
        label: 'Google',
        isLinked: hasGoogle,
        onLink: !hasGoogle ? () => _linkGoogle(context) : null,
        onUnlink: canUnlink && hasGoogle ? () => _unlinkProvider(context, 'google') : null,
        isLoading: _isLinkingOrUnlinking,
        linkButtonWidget: kIsWeb && !hasGoogle
            ? oauth_web.getGoogleSignInButtonWidget(OAuthSignInService.googleSignInForWeb)
            : null,
      ),
      _linkedAccountRow(
        context,
        providerKey: 'apple',
        label: 'Apple',
        isLinked: hasApple,
        onLink: !hasApple ? () => _linkApple(context) : null,
        onUnlink: canUnlink && hasApple ? () => _unlinkProvider(context, 'apple') : null,
        isLoading: _isLinkingOrUnlinking,
      ),
    ];
  }

  Widget _linkedAccountRow(
    BuildContext context, {
    required String providerKey,
    required String label,
    required bool isLinked,
    VoidCallback? onLink,
    VoidCallback? onUnlink,
    required bool isLoading,
    Widget? linkButtonWidget,
  }) {
    final icon = providerKey == 'password'
        ? Icons.lock_outline
        : (providerKey == 'google' ? Icons.g_mobiledata : Icons.apple);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          if (isLinked)
            Text(
              AppLocalizations.of(context)!.profileLinked,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          if (linkButtonWidget != null) ...[
            const SizedBox(width: 8),
            linkButtonWidget,
          ] else if (onLink != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: isLoading ? null : onLink,
              child: Text(AppLocalizations.of(context)!.profileLink),
            ),
          ],
          if (onUnlink != null) ...[
            const SizedBox(width: 4),
            TextButton(
              onPressed: isLoading ? null : onUnlink,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(AppLocalizations.of(context)!.profileUnlink),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _linkGoogleWithToken(String idToken) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _isLinkingOrUnlinking = true);
    try {
      final linkResult = await authProvider.linkGoogle(idToken);
      if (!mounted) return;
      setState(() => _isLinkingOrUnlinking = false);
      if (linkResult['success'] == true) {
        setState(() => _linkedProviders = linkResult['providers'] as List<String>? ?? _linkedProviders);
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.profileGoogleAccountLinked);
      } else {
        AppSnackbar.showError(context, linkResult['message'] as String? ?? AppLocalizations.of(context)!.profileFailedToLink);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLinkingOrUnlinking = false);
      AppSnackbar.showError(context, AppLocalizations.of(context)!.profileAccountError(e.toString()));
    }
  }

  Future<void> _linkGoogle(BuildContext context) async {
    if (kIsWeb) {
      // Web: use GIS button; pending callback is set in initState and will call _linkGoogleWithToken.
      return;
    }
    setState(() => _isLinkingOrUnlinking = true);
    try {
      final result = await OAuthSignInService.signInWithGoogle(forceAccountPicker: true);
      if (result == null) {
        if (mounted) setState(() => _isLinkingOrUnlinking = false);
        return;
      }
      if (!mounted) return;
      await _linkGoogleWithToken(result.idToken);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLinkingOrUnlinking = false);
      AppSnackbar.showError(context, AppLocalizations.of(context)!.profileAccountError(e.toString()));
    }
  }

  Future<void> _linkApple(BuildContext context) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _isLinkingOrUnlinking = true);
    try {
      final result = await OAuthSignInService.signInWithApple();
      if (result == null) {
        if (mounted) setState(() => _isLinkingOrUnlinking = false);
        return;
      }
      if (!mounted) return;
      final linkResult = await authProvider.linkApple(
        idToken: result.idToken,
        email: result.email,
        fullName: result.fullName,
      );
      if (!mounted) return;
      setState(() => _isLinkingOrUnlinking = false);
      if (linkResult['success'] == true) {
        setState(() => _linkedProviders = linkResult['providers'] as List<String>? ?? _linkedProviders);
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.profileAppleAccountLinked);
      } else {
        AppSnackbar.showError(context, linkResult['message'] as String? ?? AppLocalizations.of(context)!.profileFailedToLink);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLinkingOrUnlinking = false);
      AppSnackbar.showError(context, AppLocalizations.of(context)!.profileAccountError(e.toString()));
    }
  }

  Future<void> _unlinkProvider(BuildContext dialogContext, String provider) async {
    final authProvider = Provider.of<AuthProvider>(dialogContext, listen: false);
    final l10n = AppLocalizations.of(dialogContext)!;
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.profileUnlinkAccountTitle),
        content: Text(
          l10n.profileUnlinkAccountMessage(provider),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.profileUnlink, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isLinkingOrUnlinking = true);
    final result = await authProvider.unlinkProvider(provider);
    if (!mounted) return;
    setState(() => _isLinkingOrUnlinking = false);
    if (result['success'] == true) {
      setState(() => _linkedProviders = result['providers'] as List<String>? ?? _linkedProviders);
      AppSnackbar.showSuccess(context, result['message'] as String? ?? AppLocalizations.of(context)!.profileUnlinked);
    } else {
      AppSnackbar.showError(context, result['message'] as String? ?? AppLocalizations.of(context)!.profileCannotUnlink);
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      oauth_web.setPendingWebGoogleSignIn(null);
    }
    _usernameCheckTimer?.cancel();
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onUsernameChanged() {
    final username = _usernameController.text.trim();
    
    // Cancel previous timer
    _usernameCheckTimer?.cancel();
    
    // If username is same as current, mark as available
    if (username == widget.currentUser.username) {
      setState(() {
        _usernameAvailable = true;
        _usernameError = null;
        _isCheckingUsername = false;
      });
      return;
    }

    // If username is too short, don't check yet
    if (username.length < 3) {
      setState(() {
        _usernameAvailable = null;
        _usernameError = null;
        _isCheckingUsername = false;
      });
      return;
    }

    // Set checking state
    setState(() {
      _isCheckingUsername = true;
      _usernameAvailable = null;
      _usernameError = null;
    });

    // Debounce: wait 500ms before checking
    _usernameCheckTimer = Timer(const Duration(milliseconds: 500), () {
      _checkUsernameAvailability(username);
    });
  }

  Future<void> _checkUsernameAvailability(String username) async {
    if (username == widget.currentUser.username) {
      setState(() {
        _usernameAvailable = true;
        _isCheckingUsername = false;
      });
      return;
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.checkUsernameAvailability(username);

    if (mounted) {
      setState(() {
        _isCheckingUsername = false;
        if (result['success'] == true) {
          _usernameAvailable = result['available'] as bool? ?? false;
          _usernameError = _usernameAvailable! ? null : AppLocalizations.of(context)!.profileUsernameNotAvailable;
        } else {
          _usernameAvailable = false;
          _usernameError = result['message'] as String? ?? AppLocalizations.of(context)!.profileErrorCheckingUsername;
        }
      });
    }
  }

  void _onAppLanguageSelected(String code) {
    setState(() => _selectedAppLanguageCode = code);
  }

  Future<void> _saveSettings() async {
    // Apply app settings (appearance + languages) first; they don't require form validation
    if (_pendingThemeMode != null) {
      widget.onThemeModeChanged(_pendingThemeMode!);
      setState(() => _pendingThemeMode = null);
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Validate password if new password is provided
    if (_newPasswordController.text.isNotEmpty) {
      final hasPasswordLinked = _linkedProviders.contains('password');
      if (hasPasswordLinked && _currentPasswordController.text.isEmpty) {
        setState(() {
          _saveError = AppLocalizations.of(context)!.profileCurrentPasswordRequired;
        });
        return;
      }
      if (_newPasswordController.text != _confirmPasswordController.text) {
        setState(() {
          _saveError = AppLocalizations.of(context)!.authPasswordsDoNotMatch;
        });
        return;
      }
    }

    // Validate username availability if changed
    if (_usernameController.text.trim() != widget.currentUser.username) {
      if (_usernameAvailable != true) {
        setState(() {
          _saveError = AppLocalizations.of(context)!.profilePleaseWaitUsernameCheck;
        });
        return;
      }
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Update profile
    final profileResult = await authProvider.updateUserProfile(
      fullName: _fullNameController.text.trim().isEmpty 
          ? null 
          : _fullNameController.text.trim(),
      username: _usernameController.text.trim() != widget.currentUser.username
          ? _usernameController.text.trim()
          : null,
      email: _emailController.text.trim() != widget.currentUser.email
          ? _emailController.text.trim()
          : null,
      password: _newPasswordController.text.isNotEmpty
          ? _newPasswordController.text
          : null,
      currentPassword: _newPasswordController.text.isNotEmpty && _currentPasswordController.text.isNotEmpty
          ? _currentPasswordController.text
          : null,
    );

    if (profileResult['success'] != true) {
      setState(() {
        _isSaving = false;
        _saveError = profileResult['message'] as String? ?? AppLocalizations.of(context)!.profileFailedToUpdateProfile;
      });
      return;
    }

    // Update languages if changed
    if (_selectedNativeLanguage != widget.currentUser.langNative ||
        _selectedLearningLanguage != widget.currentUser.langLearning) {
      final langResult = await authProvider.updateUserLanguages(
        _selectedNativeLanguage != widget.currentUser.langNative
            ? _selectedNativeLanguage
            : null,
        _selectedLearningLanguage != widget.currentUser.langLearning
            ? _selectedLearningLanguage
            : null,
      );

      if (langResult['success'] != true) {
        setState(() {
          _isSaving = false;
          _saveError = langResult['message'] as String? ?? AppLocalizations.of(context)!.profileFailedToUpdateLanguages;
        });
        return;
      }
    }

    // Apply app language only on save
    final appLocaleProvider = Provider.of<AppLocaleProvider>(context, listen: false);
    final appLanguageChanged = _selectedAppLanguageCode != null &&
        _selectedAppLanguageCode != appLocaleProvider.locale?.languageCode;
    if (appLanguageChanged) {
      await appLocaleProvider.setLocale(Locale(_selectedAppLanguageCode!));
    }

    if (mounted) {
      setState(() {
        _isSaving = false;
      });
      // When we just changed app language, context still has old locale until rebuild; use new locale's translation
      final successMessage = appLanguageChanged
          ? (await AppLocalizations.delegate.load(Locale(_selectedAppLanguageCode!))).settingsSavedSuccessfully
          : AppLocalizations.of(context)!.settingsSavedSuccessfully;
      AppSnackbar.showSuccess(context, successMessage);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return DefaultTabController(
          length: 2,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                  child: Row(
                    children: [
                      Text(
                        AppLocalizations.of(context)!.settingsTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                // Tabs: App & Profile, Account
                TabBar(
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                tabs: [
                  Tab(text: AppLocalizations.of(context)!.settingsAppAndProfileTab),
                  Tab(text: AppLocalizations.of(context)!.profileAccountTab),
                ],
              ),
              // Content
              Flexible(
                child: Form(
                  key: _formKey,
                  child: TabBarView(
                    children: [
                      _buildAppAndProfileTab(context),
                      _buildAccountTab(context),
                    ],
                  ),
                ),
              ),
              // Error and Save/Cancel (shared across tabs)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_saveError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Text(
                          _saveError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                            child: Text(AppLocalizations.of(context)!.commonCancelButton),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _saveSettings,
                            child: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(AppLocalizations.of(context)!.commonSaveButton),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        );
      },
    );
  }

  Widget _buildAppAndProfileTab(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          // --- App settings (first) ---
          _buildAppearanceRow(context),
          const SizedBox(height: 18),
          _buildLanguagesSection(context),
          const SizedBox(height: 24),
          // --- Profile settings (below app settings) ---
          ..._buildProfileTabContent(context),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }

  Widget _buildAppearanceRow(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final borderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: borderSide,
    );
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    final effectiveMode = _pendingThemeMode ?? widget.themeMode;
    return _buildLanguageRow(
      context: context,
      theme: theme,
      outlineBorder: outlineBorder,
      label: l10n.settingsAppearance,
      description: l10n.settingsAppearanceDescription,
      finePrintStyle: finePrintStyle,
      dropdown: DropdownButtonFormField<ThemeMode>(
        value: effectiveMode,
        decoration: InputDecoration(
          border: outlineBorder,
          enabledBorder: outlineBorder,
          focusedBorder: outlineBorder,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
          isDense: true,
        ),
        isExpanded: true,
        isDense: true,
        items: [
          DropdownMenuItem(
            value: ThemeMode.light,
            child: Text(l10n.settingsAppearanceLight, style: theme.textTheme.bodyMedium),
          ),
          DropdownMenuItem(
            value: ThemeMode.dark,
            child: Text(l10n.settingsAppearanceDark, style: theme.textTheme.bodyMedium),
          ),
          DropdownMenuItem(
            value: ThemeMode.system,
            child: Text(l10n.settingsAppearanceDevice, style: theme.textTheme.bodyMedium),
          ),
        ],
        onChanged: (ThemeMode? value) {
          if (value != null) {
            setState(() => _pendingThemeMode = value);
          }
        },
      ),
    );
  }

  Widget _buildLanguagesSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final borderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: borderSide,
    );
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // App language: label + fine print left, dropdown right
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelApp,
          description: l10n.settingsAppLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer<AppLocaleProvider>(
            builder: (context, appLocale, _) {
              final currentCode = _selectedAppLanguageCode ??
                  appLocale.locale?.languageCode ??
                  'en';
              final appLanguages = [
                Language(code: 'en', name: l10n.settingsAppLanguageEnglish),
                Language(code: 'nl', name: l10n.settingsAppLanguageDutch),
                Language(code: 'lt', name: l10n.settingsAppLanguageLithuanian),
              ]..sort((a, b) => a.name.compareTo(b.name));
              return DropdownButtonFormField<String>(
                value: currentCode,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                items: appLanguages
                    .map(
                      (lang) => DropdownMenuItem<String>(
                        value: lang.code,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LanguageFlagWidget(
                              languageCode: lang.code,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                lang.name,
                                style: theme.textTheme.bodyMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (code) {
                  if (code != null) _onAppLanguageSelected(code);
                },
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        // Native language
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelNative,
          description: l10n.settingsNativeLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer<LanguagesProvider>(
            builder: (context, langProvider, _) {
              final languages = List<Language>.from(langProvider.languages)
                ..sort((a, b) =>
                    getLanguageDisplayName(context, a)
                        .compareTo(getLanguageDisplayName(context, b)));
              final idx = _selectedNativeLanguage != null &&
                      _selectedNativeLanguage!.isNotEmpty
                  ? languages.indexWhere((l) => l.code == _selectedNativeLanguage)
                  : -1;
              final value = idx >= 0 ? languages[idx] : null;
              return DropdownButtonFormField<Language?>(
                value: value,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                hint: Text(
                  '—',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                items: [
                  DropdownMenuItem<Language?>(
                    value: null,
                    child: Text(
                      '—',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  ...languages.map(
                    (lang) => DropdownMenuItem<Language?>(
                      value: lang,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LanguageFlagWidget(
                            languageCode: lang.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, lang),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: langProvider.isLoading
                    ? null
                    : (lang) {
                        setState(() {
                          _selectedNativeLanguage = lang?.code;
                        });
                      },
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        // Learning language
        _buildLanguageRow(
          context: context,
          theme: theme,
          outlineBorder: outlineBorder,
          label: l10n.settingsLanguageLabelLearning,
          description: l10n.settingsLearningLanguageDescription,
          finePrintStyle: finePrintStyle,
          dropdown: Consumer<LanguagesProvider>(
            builder: (context, langProvider, _) {
              final languages = List<Language>.from(langProvider.languages)
                ..sort((a, b) =>
                    getLanguageDisplayName(context, a)
                        .compareTo(getLanguageDisplayName(context, b)));
              final idx = _selectedLearningLanguage != null &&
                      _selectedLearningLanguage!.isNotEmpty
                  ? languages.indexWhere((l) => l.code == _selectedLearningLanguage)
                  : -1;
              final value = idx >= 0 ? languages[idx] : null;
              return DropdownButtonFormField<Language?>(
                value: value,
                decoration: InputDecoration(
                  border: outlineBorder,
                  enabledBorder: outlineBorder,
                  focusedBorder: outlineBorder,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  isDense: true,
                ),
                isExpanded: true,
                isDense: true,
                hint: Text(
                  '—',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                items: [
                  DropdownMenuItem<Language?>(
                    value: null,
                    child: Text(
                      '—',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                  ...languages.map(
                    (lang) => DropdownMenuItem<Language?>(
                      value: lang,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LanguageFlagWidget(
                            languageCode: lang.code,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              getLanguageDisplayName(context, lang),
                              style: theme.textTheme.bodyMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: langProvider.isLoading
                    ? null
                    : (lang) {
                        setState(() {
                          _selectedLearningLanguage = lang?.code;
                        });
                      },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLanguageRow({
    required BuildContext context,
    required ThemeData theme,
    required InputBorder outlineBorder,
    required String label,
    required String description,
    required TextStyle? finePrintStyle,
    required Widget dropdown,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: finePrintStyle,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 160,
          child: dropdown,
        ),
      ],
    );
  }

  Widget _buildAccountTab(BuildContext context) {
    final isFree = !widget.currentUser.isSubscriber;
    final primary = Theme.of(context).colorScheme.primary;
    final surface = Theme.of(context).colorScheme.surface;
    final outline = Theme.of(context).colorScheme.outline;
    return SingleChildScrollView(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          // Subscription Status
          Text(
            AppLocalizations.of(context)!.profileSubscriptionStatus,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  decoration: BoxDecoration(
                    color: isFree ? primary.withValues(alpha: 0.12) : surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isFree ? primary : outline.withValues(alpha: 0.3),
                      width: isFree ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: 20,
                        color: isFree ? primary : outline,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppLocalizations.of(context)!.profileFree,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: isFree ? FontWeight.w600 : FontWeight.w500,
                          color: isFree ? primary : outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  decoration: BoxDecoration(
                    color: !isFree ? primary.withValues(alpha: 0.12) : surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: !isFree ? primary : outline.withValues(alpha: 0.3),
                      width: !isFree ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.workspace_premium,
                        size: 20,
                        color: !isFree ? primary : outline,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppLocalizations.of(context)!.profileSubscribed,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: !isFree ? FontWeight.w600 : FontWeight.w500,
                          color: !isFree ? primary : outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // # of # cards today
          if (_quotaLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Text(
              _remainingToday != null && _dailyLimit != null
                  ? AppLocalizations.of(context)!.profileCardsTodayQuota(_remainingToday.toString(), _dailyLimit.toString())
                  : AppLocalizations.of(context)!.profileCardsPerDayLimit((widget.currentUser.isSubscriber ? 20 : 5).toString()),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          const SizedBox(height: 22),

          Text(
            AppLocalizations.of(context)!.profileEmailAndPassword,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          // Email
          TextFormField(
            controller: _emailController,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.authEmailLabel,
              border: const OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return AppLocalizations.of(context)!.authEmailRequired;
              }
              if (!value.contains('@')) {
                return AppLocalizations.of(context)!.authValidEmail;
              }
              return null;
            },
          ),
          // Password Section
          const SizedBox(height: 16),
          TextFormField(
            controller: _currentPasswordController,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.profileCurrentPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _newPasswordController,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.profileNewPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
            validator: (value) {
              if (_newPasswordController.text.isNotEmpty &&
                  (value == null || value.length < 6)) {
                return AppLocalizations.of(context)!.authPasswordMin6Characters;
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.profileConfirmNewPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
            validator: (value) {
              if (_newPasswordController.text.isNotEmpty &&
                  value != _newPasswordController.text) {
                return AppLocalizations.of(context)!.authPasswordsDoNotMatch;
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          // Sign-in methods
          Text(
            AppLocalizations.of(context)!.profileSignInMethods,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (_isLoadingLinked)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            ..._buildLinkedAccountsRows(context),
          const SizedBox(height: 24),
          // Log out
          Text(
            AppLocalizations.of(context)!.profileLogout,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onLogout == null
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onLogout!();
                    },
              icon: Icon(Icons.logout, size: 18, color: Theme.of(context).colorScheme.onSurface),
              label: Text(AppLocalizations.of(context)!.profileLogout),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
              ),
            ),
          ),
          const SizedBox(height: 32),
          // Delete all data (keep account)
          Text(
            AppLocalizations.of(context)!.settingsDeleteAllDataSection,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _requestDeleteAllData,
              icon: Icon(Icons.delete_sweep, color: Theme.of(context).colorScheme.error),
              label: Text(
                AppLocalizations.of(context)!.settingsDeleteAllDataButton,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Delete account
          Text(
            AppLocalizations.of(context)!.settingsDeleteAccountSection,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _requestDeleteAccount,
              icon: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
              label: Text(
                AppLocalizations.of(context)!.settingsDeleteAccountButton,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
    );
  }

  Future<void> _requestDeleteAllData() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final text = confirmController.text.trim();
          final canConfirm = text == 'DELETE DATA';
          return AlertDialog(
            title: Text(l10n.settingsDeleteAllDataDialogTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.settingsDeleteAllDataDialogBody),
                  const SizedBox(height: 20),
                  Text(l10n.settingsDeleteAllDataConfirmPrompt),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmController,
                    decoration: InputDecoration(
                      hintText: l10n.settingsDeleteAllDataConfirmHint,
                      border: const OutlineInputBorder(),
                      errorBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: canConfirm ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(
                  l10n.settingsDeleteAllDataButton,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          );
        },
      ),
    );
    confirmController.dispose();
    if (confirmed != true || !mounted) return;
    Navigator.of(context).pop(AccountSettingsResult.deleteAllData);
  }

  Future<void> _requestDeleteAccount() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final text = confirmController.text.trim();
          final canConfirm = text == 'DELETE';
          return AlertDialog(
            title: Text(l10n.settingsDeleteAccountDialogTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.settingsDeleteAccountDialogBody),
                  const SizedBox(height: 20),
                  Text(l10n.settingsDeleteAccountConfirmPrompt),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmController,
                    decoration: InputDecoration(
                      hintText: l10n.settingsDeleteAccountConfirmHint,
                      border: const OutlineInputBorder(),
                      errorBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: canConfirm ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(
                  l10n.settingsDeleteAccountButton,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          );
        },
      ),
    );
    confirmController.dispose();
    if (confirmed != true || !mounted) return;
    // Close sheet first so when logout() triggers rebuild the sheet is not in the tree.
    // Caller (profile screen) will perform deleteAccount() and show snackbar.
    Navigator.of(context).pop(AccountSettingsResult.deleteAccount);
  }

  static String _getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  Future<void> _pickProfileImage() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null || _isUploadingImage) return;
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image == null) return;
      if (!mounted) return;
      setState(() => _isUploadingImage = true);
      final bytes = await image.readAsBytes();
      final filename = image.name.isEmpty ? 'profile.jpg' : image.name;
      final result = await authProvider.uploadProfileImage(
        (bytes: bytes, filename: filename),
      );
      if (!mounted) return;
      setState(() => _isUploadingImage = false);
      if (result['success'] == true) {
        AppSnackbar.showSuccess(
          context,
          result['message'] as String? ?? AppLocalizations.of(context)!.settingsSavedSuccessfully,
        );
      } else {
        AppSnackbar.showError(
          context,
          result['message'] as String? ?? AppLocalizations.of(context)!.profileFailedToUpdateProfile,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingImage = false);
        AppSnackbar.showError(context, 'Failed to upload: ${e.toString()}');
      }
    }
  }

  List<Widget> _buildProfileTabContent(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    return [
      // Profile row: label + fine print left, image picker right (same style as Appearance / Languages)
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.navProfile,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.settingsProfileDescription,
                  style: finePrintStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Consumer<AuthProvider>(
            builder: (context, authProvider, _) {
              final user = authProvider.currentUser ?? widget.currentUser;
              return GestureDetector(
                onTap: _isUploadingImage ? null : _pickProfileImage,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primaryContainer,
                  ),
                  child: _isUploadingImage
                      ? Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              scheme.primary,
                            ),
                          ),
                        )
                      : user.imageUrl != null && user.imageUrl!.isNotEmpty
                          ? ClipOval(
                              child: Image.network(
                                _getImageUrl(user.imageUrl!),
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                cacheWidth: 128,
                                cacheHeight: 128,
                                filterQuality: FilterQuality.low,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.person,
                                  size: 64,
                                  color: scheme.primary,
                                ),
                              ),
                            )
                          : Icon(
                              Icons.person,
                              size: 64,
                              color: scheme.primary,
                            ),
                ),
              );
            },
          ),
        ],
      ),
      const SizedBox(height: 18),
      // Username
      TextFormField(
        controller: _usernameController,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context)!.profileUsernameLabel,
          border: const OutlineInputBorder(),
          suffixIcon: _isCheckingUsername
              ? const Padding(
                  padding: EdgeInsets.all(12.0),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _usernameAvailable == true
                  ? const Icon(Icons.check_circle, color: Colors.green)
                  : _usernameAvailable == false
                      ? const Icon(Icons.cancel, color: Colors.red)
                      : null,
          errorText: _usernameError,
        ),
        validator: (value) {
          final l10n = AppLocalizations.of(context)!;
          if (value == null || value.trim().isEmpty) {
            return l10n.profileUsernameRequired;
          }
          if (value.trim().length < 3) {
            return l10n.profileUsernameMin3;
          }
          if (value.trim().length > 50) {
            return l10n.profileUsernameMax50;
          }
          if (_usernameController.text.trim() != widget.currentUser.username &&
              _usernameAvailable != true) {
            return l10n.profileUsernameNotAvailable;
          }
          return null;
        },
      ),
      const SizedBox(height: 16),
      // Full Name (counter hidden, maxLength still enforced)
      TextFormField(
        controller: _fullNameController,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context)!.profileFullNameLabel,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
        textCapitalization: TextCapitalization.words,
        maxLength: 200,
      ),
    ];
  }
}

