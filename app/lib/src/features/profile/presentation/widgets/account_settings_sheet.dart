import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/profile/domain/account_error_message.dart';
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

  final _newPasswordFocus = FocusNode();
  bool _appleAvailable = false;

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
    final account = context.read<AccountController>();
    // Firebase holds the sign-in email; the Talivo copy catches up on next sign-in.
    _emailController.text = account.email ?? widget.currentUser.email;
    _selectedNativeLanguage = widget.currentUser.langNative;
    _selectedLearningLanguage = widget.currentUser.langLearning;

    _usernameController.addListener(_onUsernameChanged);
    account.isAvailable(SignInMethod.apple).then((available) {
      if (mounted && available) setState(() => _appleAvailable = true);
    });
  }

  List<Widget> _buildLinkedAccountsRows(BuildContext context) {
    final account = context.watch<AccountController>();
    final l10n = AppLocalizations.of(context)!;
    final methods = account.methods
        .where((m) => m != SignInMethod.apple || _appleAvailable || account.linked.contains(m));
    return [
      for (final method in SignInMethod.values.where(methods.contains))
        _linkedAccountRow(
          context,
          providerKey: method.name,
          label: method == SignInMethod.password ? l10n.authPasswordLabel : method.label,
          buttonLabel: account.linked.contains(method) ? l10n.profileUnlink : l10n.profileLink,
          onAction: account.linked.contains(method)
              ? (account.canUnlink(method) ? () => _unlinkProvider(context, method) : null)
              : () => _link(method),
          isDestructiveAction: account.linked.contains(method),
          isLoading: account.busy == method,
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
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: colorScheme.onSurface,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IgnorePointer(
            ignoring: isLoading,
            child: FilledButton.tonalIcon(
              onPressed: onAction,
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
          ),
        ],
      ),
    );
  }

  /// Google and Apple link here; a password is added with the fields above.
  Future<void> _link(SignInMethod method) async {
    if (method == SignInMethod.password) {
      _newPasswordFocus.requestFocus();
      AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.profileAddPasswordHint);
      return;
    }
    try {
      await context.read<AccountController>().link(method);
    } catch (error) {
      if (mounted) AppSnackbar.showError(context, accountErrorMessage(error));
    }
  }

  Future<void> _unlinkProvider(BuildContext dialogContext, SignInMethod method) async {
    final account = context.read<AccountController>();
    final l10n = AppLocalizations.of(dialogContext)!;
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.profileUnlinkAccountTitle),
        content: Text(l10n.profileUnlinkAccountMessage(method.label)),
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
    try {
      await account.unlink(method);
    } catch (error) {
      if (mounted) AppSnackbar.showError(context, accountErrorMessage(error));
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _tabController = null;
    _newPasswordFocus.dispose();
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

  /// Profile fields go to Talivo; email and password go to Firebase.
  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    final account = context.read<AccountController>();
    final newEmail = _emailController.text.trim();
    final emailChanged = newEmail.isNotEmpty && newEmail != account.email;
    final newPassword = _newPasswordController.text;
    final currentPassword = _currentPasswordController.text;

    if (newPassword.isNotEmpty && newPassword != _confirmPasswordController.text) {
      setState(() => _saveError = l10n.authPasswordsDoNotMatch);
      return;
    }
    if ((emailChanged || newPassword.isNotEmpty) && account.hasPassword && currentPassword.isEmpty) {
      setState(() => _saveError = l10n.profileCurrentPasswordRequired);
      return;
    }
    if (_usernameController.text.trim() != widget.currentUser.username && _usernameAvailable != true) {
      setState(() => _saveError = l10n.profilePleaseWaitUsernameCheck);
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    String? notice;
    try {
      if (newPassword.isNotEmpty) {
        final done = await account.setPassword(currentPassword: currentPassword, newPassword: newPassword);
        if (!done) return;
      }
      if (emailChanged) {
        final sent = await account.changeEmail(newEmail, currentPassword: currentPassword);
        if (!sent) return;
        notice = l10n.profileEmailConfirmationSent(newEmail);
      }
      if (!mounted) return;
      final profileResult = await Provider.of<AuthProvider>(context, listen: false).updateUserProfile(
        fullName: _fullNameController.text.trim().isEmpty ? null : _fullNameController.text.trim(),
        username: _usernameController.text.trim() != widget.currentUser.username
            ? _usernameController.text.trim()
            : null,
      );
      if (profileResult['success'] != true) {
        throw ApiException(profileResult['message'] as String? ?? l10n.profileFailedToUpdateProfile);
      }
    } catch (error) {
      if (mounted) setState(() => _saveError = accountErrorMessage(error));
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    AppSnackbar.showSuccess(context, notice ?? l10n.settingsSavedSuccessfully);
    Navigator.of(context).pop();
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
    final currentThemeMode =
        Provider.of<ThemeModeProvider>(context).themeMode;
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
                        themeMode: currentThemeMode,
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
                          if (_newPasswordController.text.isNotEmpty &&
                              (value == null || value.length < AccountException.minPasswordLength)) {
                            return AppLocalizations.of(context)!.authPasswordMin8Characters;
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
                        hasPassword: context.watch<AccountController>().hasPassword,
                        newPasswordFocusNode: _newPasswordFocus,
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
