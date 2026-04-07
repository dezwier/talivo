import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';
import 'package:archipelago/src/features/profile/data/oauth_web_stub.dart' if (dart.library.html) 'package:archipelago/src/features/profile/data/oauth_web_impl.dart' as oauth_web;
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_result.dart';
export 'account_settings_result.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_delete_dialogs.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_tab.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_profile_tab.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_account_tab.dart';

class AccountSettingsSheet extends StatefulWidget {
  final User currentUser;
  final ThemeMode themeMode;
  final void Function(ThemeMode) onThemeModeChanged;
  final ScrollController? scrollController;

  const AccountSettingsSheet({
    super.key,
    required this.currentUser,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.scrollController,
  });

  @override
  State<AccountSettingsSheet> createState() => _AccountSettingsSheetState();
}

class _AccountSettingsSheetState extends State<AccountSettingsSheet> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  TabController? _tabController;
  int _selectedTabIndex = 0;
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
  String? _selectedAppLanguageCode;
  bool _isUploadingImage = false;
  final ImagePicker _imagePicker = ImagePicker();

  List<String> _linkedProviders = [];
  bool _isLoadingLinked = false;
  bool _isLinkingOrUnlinking = false;

  int? _dailyLimit;
  int? _remainingToday;
  bool _quotaLoading = true;
  bool _quotaRefetchedSinceVisible = false;

  bool _exportQuotaLoading = true;
  int? _exportLimit;
  int? _exportRemainingThisWeek;
  String? _exportResetsAt;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) return;
      setState(() => _selectedTabIndex = _tabController!.index);
    });
    _fullNameController.text = widget.currentUser.fullName ?? '';
    _usernameController.text = widget.currentUser.username;
    _emailController.text = widget.currentUser.email;
    _selectedNativeLanguage = widget.currentUser.langNative;
    _selectedLearningLanguage = widget.currentUser.langLearning;

    _usernameController.addListener(_onUsernameChanged);
    _loadLinkedAccounts();
    _loadDailyQuota();
    _loadExportQuota();
    _quotaRefetchedSinceVisible = true;
    if (kIsWeb) {
      oauth_web.setPendingWebGoogleSignIn(_onWebGoogleSignInResult);
    }
  }

  void _onWebGoogleSignInResult(GoogleSignInResult result) {
    oauth_web.setPendingWebGoogleSignIn(null);
    if (!mounted) return;
    _linkGoogleWithToken(result.idToken, result.accessToken);
  }

  /// Avoid setState / snackbars while parent is still building (async completed mid-frame).
  void _resumeAfterAsync(VoidCallback fn) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Future<void>.microtask(() {
        if (!mounted) return;
        fn();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final isCurrent = route?.isCurrent ?? false;
    if (isCurrent && !_quotaRefetchedSinceVisible) {
      _quotaRefetchedSinceVisible = true;
      _loadDailyQuota();
      _loadExportQuota();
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

  Future<void> _loadExportQuota() async {
    setState(() => _exportQuotaLoading = true);
    final result = await FlashcardExportService.getExportQuota();
    if (mounted) {
      setState(() {
        _exportQuotaLoading = false;
        if (result['success'] == true) {
          final data = result['data'] as Map<String, dynamic>?;
          _exportLimit = data?['limit'] as int?;
          _exportRemainingThisWeek = data?['remaining_this_week'] as int?;
          _exportResetsAt = data?['resets_at'] as String?;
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
        buttonLabel: hasPassword ? l10n.profileUnlink : l10n.profileLink,
        onAction: hasPassword
            ? (canUnlink ? () => _unlinkProvider(context, 'password') : null)
            : null,
        isDestructiveAction: hasPassword,
        isLoading: _isLinkingOrUnlinking,
      ),
      _linkedAccountRow(
        context,
        providerKey: 'google',
        label: 'Google',
        buttonLabel: hasGoogle ? l10n.profileUnlink : l10n.profileLink,
        onAction: hasGoogle
            ? (canUnlink ? () => _unlinkProvider(context, 'google') : null)
            : _linkGoogle,
        isDestructiveAction: hasGoogle,
        isLoading: _isLinkingOrUnlinking,
      ),
      _linkedAccountRow(
        context,
        providerKey: 'apple',
        label: 'Apple',
        buttonLabel: hasApple ? l10n.profileUnlink : l10n.profileLink,
        onAction: hasApple
            ? (canUnlink ? () => _unlinkProvider(context, 'apple') : null)
            : _linkApple,
        isDestructiveAction: hasApple,
        isLoading: _isLinkingOrUnlinking,
      ),
    ];
  }

  Widget _linkedAccountRow(
    BuildContext context, {
    required String providerKey,
    required String label,
    required String buttonLabel,
    required VoidCallback? onAction,
    required bool isDestructiveAction,
    required bool isLoading,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLinked = isDestructiveAction;
    final icon = providerKey == 'password'
        ? Icons.lock_outline
        : (providerKey == 'google' ? Icons.g_mobiledata : Icons.apple);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.32),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: colorScheme.onSurface,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              onPressed: isLoading ? null : onAction,
              icon: Icon(isLinked ? Icons.link_off : Icons.link),
              label: Text(buttonLabel),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: isLinked ? colorScheme.error : colorScheme.primary,
                backgroundColor: isLinked
                    ? colorScheme.errorContainer.withValues(alpha: 0.45)
                    : colorScheme.primaryContainer.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _linkGoogleWithToken(String idToken, [String? accessToken]) async {
    final l10n = AppLocalizations.of(context)!;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _isLinkingOrUnlinking = true);
    try {
      final linkResult = await authProvider.linkGoogle(idToken, accessToken);
      _resumeAfterAsync(() {
        setState(() => _isLinkingOrUnlinking = false);
        if (linkResult['success'] == true) {
          setState(() => _linkedProviders = linkResult['providers'] as List<String>? ?? _linkedProviders);
          AppSnackbar.showSuccess(context, l10n.profileGoogleAccountLinked);
        } else {
          AppSnackbar.showError(context, linkResult['message'] as String? ?? l10n.profileFailedToLink);
        }
      });
    } catch (e) {
      _resumeAfterAsync(() {
        setState(() => _isLinkingOrUnlinking = false);
        AppSnackbar.showError(context, l10n.profileAccountError(e.toString()));
      });
    }
  }

  Future<void> _linkGoogle() async {
    if (kIsWeb) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isLinkingOrUnlinking = true);
    try {
      final result = await OAuthSignInService.signInWithGoogle(forceAccountPicker: true);
      if (result == null) {
        if (mounted) setState(() => _isLinkingOrUnlinking = false);
        return;
      }
      if (!mounted) return;
      await _linkGoogleWithToken(result.idToken, result.accessToken);
    } catch (e) {
      _resumeAfterAsync(() {
        setState(() => _isLinkingOrUnlinking = false);
        AppSnackbar.showError(context, l10n.profileAccountError(e.toString()));
      });
    }
  }

  Future<void> _linkApple() async {
    if (kIsWeb) return;
    final l10n = AppLocalizations.of(context)!;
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
        rawNonce: result.rawNonce,
        authorizationCode: result.authorizationCode,
        email: result.email,
        fullName: result.fullName,
      );
      _resumeAfterAsync(() {
        setState(() => _isLinkingOrUnlinking = false);
        if (linkResult['success'] == true) {
          setState(() => _linkedProviders = linkResult['providers'] as List<String>? ?? _linkedProviders);
          AppSnackbar.showSuccess(context, l10n.profileAppleAccountLinked);
        } else {
          AppSnackbar.showError(context, linkResult['message'] as String? ?? l10n.profileFailedToLink);
        }
      });
    } catch (e) {
      _resumeAfterAsync(() {
        setState(() => _isLinkingOrUnlinking = false);
        AppSnackbar.showError(context, l10n.profileAccountError(e.toString()));
      });
    }
  }

  Future<void> _unlinkProvider(BuildContext dialogContext, String provider) async {
    final authProvider = Provider.of<AuthProvider>(dialogContext, listen: false);
    final l10n = AppLocalizations.of(dialogContext)!;
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.profileUnlinkAccountTitle),
        content: Text(l10n.profileUnlinkAccountMessage(provider)),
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
    _tabController?.dispose();
    _tabController = null;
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
    _usernameCheckTimer?.cancel();
    if (username == widget.currentUser.username) {
      setState(() {
        _usernameAvailable = true;
        _usernameError = null;
        _isCheckingUsername = false;
      });
      return;
    }
    if (username.length < 3) {
      setState(() {
        _usernameAvailable = null;
        _usernameError = null;
        _isCheckingUsername = false;
      });
      return;
    }
    setState(() {
      _isCheckingUsername = true;
      _usernameAvailable = null;
      _usernameError = null;
    });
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

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;

    if (_newPasswordController.text.isNotEmpty) {
      final hasPasswordLinked = _linkedProviders.contains('password');
      if (hasPasswordLinked && _currentPasswordController.text.isEmpty) {
        setState(() => _saveError = AppLocalizations.of(context)!.profileCurrentPasswordRequired);
        return;
      }
      if (_newPasswordController.text != _confirmPasswordController.text) {
        setState(() => _saveError = AppLocalizations.of(context)!.authPasswordsDoNotMatch);
        return;
      }
    }

    if (_usernameController.text.trim() != widget.currentUser.username &&
        _usernameAvailable != true) {
      setState(() => _saveError = AppLocalizations.of(context)!.profilePleaseWaitUsernameCheck);
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final profileResult = await authProvider.updateUserProfile(
      fullName: _fullNameController.text.trim().isEmpty ? null : _fullNameController.text.trim(),
      username: _usernameController.text.trim() != widget.currentUser.username ? _usernameController.text.trim() : null,
      email: _emailController.text.trim() != widget.currentUser.email ? _emailController.text.trim() : null,
      password: _newPasswordController.text.isNotEmpty ? _newPasswordController.text : null,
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

    if (mounted) {
      setState(() => _isSaving = false);
      AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.settingsSavedSuccessfully);
      Navigator.of(context).pop();
    }
  }

  Future<void> _requestDeleteAllData() async {
    final confirmed = await showDeleteAllDataDialog(context);
    if (confirmed && mounted) {
      Navigator.of(context).pop(AccountSettingsResult.deleteAllData);
    }
  }

  Future<void> _requestDeleteAccount() async {
    final confirmed = await showDeleteAccountDialog(context);
    if (confirmed && mounted) {
      Navigator.of(context).pop(AccountSettingsResult.deleteAccount);
    }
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

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final controller = _tabController;
        if (controller == null) {
          return const SizedBox.shrink();
        }
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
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
              TabBar(
                controller: controller,
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                tabs: [
                  Tab(text: AppLocalizations.of(context)!.settingsAppSettingsTab),
                  Tab(text: AppLocalizations.of(context)!.navProfile),
                  Tab(text: AppLocalizations.of(context)!.profileAccountTab),
                ],
              ),
              Flexible(
                child: Form(
                  key: _formKey,
                  child: TabBarView(
                    controller: controller,
                    children: [
                      SettingsAppTab(
                        themeMode: widget.themeMode,
                        onThemeModeChanged: widget.onThemeModeChanged,
                        appLanguageCode: _selectedAppLanguageCode,
                        onAppLanguageChanged: (code) async {
                          setState(() => _selectedAppLanguageCode = code);
                          await Provider.of<AppLocaleProvider>(context, listen: false).setLocale(Locale(code));
                        },
                        nativeLanguageCode: _selectedNativeLanguage,
                        onNativeLanguageChanged: (code) async {
                          setState(() => _selectedNativeLanguage = code);
                          final l10n = AppLocalizations.of(context)!;
                          final auth = Provider.of<AuthProvider>(context, listen: false);
                          final result = await auth.updateUserLanguages(code, null);
                          if (!mounted) return;
                          if (result['success'] == true) {
                            // ignore: use_build_context_synchronously
                            AppSnackbar.showSuccess(context, l10n.settingsSavedSuccessfully);
                          } else {
                            setState(() => _selectedNativeLanguage = widget.currentUser.langNative);
                            // ignore: use_build_context_synchronously
                            AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateLanguages);
                          }
                        },
                        learningLanguageCode: _selectedLearningLanguage,
                        onLearningLanguageChanged: (code) async {
                          setState(() => _selectedLearningLanguage = code);
                          final l10n = AppLocalizations.of(context)!;
                          final auth = Provider.of<AuthProvider>(context, listen: false);
                          final result = await auth.updateUserLanguages(null, code);
                          if (!mounted) return;
                          if (result['success'] == true) {
                            // ignore: use_build_context_synchronously
                            AppSnackbar.showSuccess(context, l10n.settingsSavedSuccessfully);
                          } else {
                            setState(() => _selectedLearningLanguage = widget.currentUser.langLearning);
                            // ignore: use_build_context_synchronously
                            AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateLanguages);
                          }
                        },
                      ),
                      SettingsProfileTab(
                        currentUser: widget.currentUser,
                        fullNameController: _fullNameController,
                        usernameController: _usernameController,
                        usernameAvailable: _usernameAvailable,
                        usernameError: _usernameError,
                        isCheckingUsername: _isCheckingUsername,
                        isUploadingImage: _isUploadingImage,
                        onPickImage: _pickProfileImage,
                      ),
                      SettingsAccountTab(
                        currentUser: widget.currentUser,
                        scrollController: widget.scrollController,
                        quotaLoading: _quotaLoading,
                        dailyLimit: _dailyLimit,
                        remainingToday: _remainingToday,
                        exportQuotaLoading: _exportQuotaLoading,
                        exportLimit: _exportLimit,
                        exportRemainingThisWeek: _exportRemainingThisWeek,
                        exportResetsAt: _exportResetsAt,
                        emailController: _emailController,
                        currentPasswordController: _currentPasswordController,
                        newPasswordController: _newPasswordController,
                        confirmPasswordController: _confirmPasswordController,
                        emailValidator: (value) {
                          if (value == null || value.trim().isEmpty) return AppLocalizations.of(context)!.authEmailRequired;
                          if (!value.contains('@')) return AppLocalizations.of(context)!.authValidEmail;
                          return null;
                        },
                        newPasswordValidator: (value) {
                          if (_newPasswordController.text.isNotEmpty && (value == null || value.length < 6)) {
                            return AppLocalizations.of(context)!.authPasswordMin6Characters;
                          }
                          return null;
                        },
                        confirmPasswordValidator: (value) {
                          if (_newPasswordController.text.isNotEmpty && value != _newPasswordController.text) {
                            return AppLocalizations.of(context)!.authPasswordsDoNotMatch;
                          }
                          return null;
                        },
                        linkedAccountRows: _buildLinkedAccountsRows(context),
                        isLoadingLinked: _isLoadingLinked,
                        onRequestDeleteAllData: _requestDeleteAllData,
                        onRequestDeleteAccount: _requestDeleteAccount,
                        onOpenPremiumDrawer: ({bool showCta = true}) => showPremiumComparisonDrawer(context, showCta: showCta),
                      ),
                    ],
                  ),
                ),
              ),
              if (_selectedTabIndex != 0)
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
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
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
        );
      },
    );
  }
}
