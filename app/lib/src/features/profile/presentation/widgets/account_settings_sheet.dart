import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/profile/domain/account_error_message.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_strings_l10n.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_tab.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_profile_tab.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_subscription_header.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The settings sheet: App, Profile and Account tabs (see learnfromdata
/// shared/account/SPEC.md). Save only saves the Profile tab; the Account tab
/// is the shared `AccountTab`, where each section has its own button.
class AccountSettingsSheet extends StatefulWidget {
  final User currentUser;
  final ScrollController? scrollController;

  /// After "Delete data" succeeded (e.g. reload the profile's statistics).
  final VoidCallback? onDataDeleted;

  const AccountSettingsSheet({
    super.key,
    required this.currentUser,
    this.scrollController,
    this.onDataDeleted,
  });

  @override
  State<AccountSettingsSheet> createState() => _AccountSettingsSheetState();
}

class _AccountSettingsSheetState extends State<AccountSettingsSheet> with TickerProviderStateMixin {
  static const _profileTabIndex = 1;

  late final TabController _tabController;
  int _selectedTabIndex = 0;
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();

  Timer? _usernameCheckTimer;
  bool _isCheckingUsername = false;
  bool? _usernameAvailable;
  String? _usernameError;
  bool _isSaving = false;
  String? _saveError;

  String? _selectedNativeLanguage;
  String? _selectedLearningLanguage;
  bool _isUploadingImage = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() => _selectedTabIndex = _tabController.index);
    });
    _fullNameController.text = widget.currentUser.fullName ?? '';
    _usernameController.text = widget.currentUser.username;
    _selectedNativeLanguage = widget.currentUser.langNative;
    _selectedLearningLanguage = widget.currentUser.langLearning;
  }

  @override
  void dispose() {
    _tabController.dispose();
    _usernameCheckTimer?.cancel();
    _fullNameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String value) {
    final username = value.trim();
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
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.checkUsernameAvailability(username);
    // A newer check (or none) applies once the field has changed again.
    if (!mounted || _usernameController.text.trim() != username) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _isCheckingUsername = false;
      if (result['success'] == true) {
        _usernameAvailable = result['available'] as bool? ?? false;
        _usernameError = _usernameAvailable! ? null : l10n.profileUsernameNotAvailable;
      } else {
        _usernameAvailable = false;
        _usernameError = result['message'] as String? ?? l10n.profileErrorCheckingUsername;
      }
    });
  }

  /// The username's problem before saving, or null when it can be saved.
  String? _usernameProblem(AppLocalizations l10n) {
    final username = _usernameController.text.trim();
    if (username.isEmpty) return l10n.profileUsernameRequired;
    if (username.length < 3) return l10n.profileUsernameMin3;
    if (username.length > 50) return l10n.profileUsernameMax50;
    if (username == widget.currentUser.username) return null;
    if (_isCheckingUsername || _usernameAvailable == null) return l10n.profilePleaseWaitUsernameCheck;
    if (_usernameAvailable != true) return l10n.profileUsernameNotAvailable;
    return null;
  }

  /// Saves the Profile tab (username and full name) to Talivo.
  Future<void> _saveProfile() async {
    final l10n = AppLocalizations.of(context)!;
    final problem = _usernameProblem(l10n);
    if (problem != null) {
      setState(() => _saveError = problem);
      return;
    }
    final username = _usernameController.text.trim();
    final fullName = _fullNameController.text.trim();
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    try {
      final result = await Provider.of<AuthProvider>(context, listen: false).updateUserProfile(
        fullName: fullName.isEmpty ? null : fullName,
        username: username != widget.currentUser.username ? username : null,
      );
      if (result['success'] != true) {
        throw ApiException(result['message'] as String? ?? l10n.profileFailedToUpdateProfile);
      }
    } catch (error) {
      if (mounted) setState(() => _saveError = accountErrorMessage(error));
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted) return;
    AppSnackbar.showSuccess(context, l10n.settingsSavedSuccessfully);
    Navigator.of(context).pop();
  }

  Future<void> _pickProfileImage() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (authProvider.currentUser == null || _isUploadingImage) return;
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;
      setState(() => _isUploadingImage = true);
      final bytes = await image.readAsBytes();
      final filename = image.name.isEmpty ? 'profile.jpg' : image.name;
      final result = await authProvider.uploadProfileImage((bytes: bytes, filename: filename));
      if (!mounted) return;
      setState(() => _isUploadingImage = false);
      final l10n = AppLocalizations.of(context)!;
      if (result['success'] == true) {
        AppSnackbar.showSuccess(context, result['message'] as String? ?? l10n.settingsSavedSuccessfully);
      } else {
        AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateProfile);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingImage = false);
        AppSnackbar.showError(context, 'Failed to upload: ${e.toString()}');
      }
    }
  }

  /// Saves one of the App tab's languages; [revert] undoes the selection on failure.
  Future<void> _saveLanguage({String? native, String? learning, required VoidCallback revert}) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await Provider.of<AuthProvider>(context, listen: false).updateUserLanguages(native, learning);
    if (!mounted) return;
    if (result['success'] == true) {
      AppSnackbar.showSuccess(context, l10n.settingsSavedSuccessfully);
    } else {
      setState(revert);
      AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateLanguages);
    }
  }

  void _showAccountMessage(String message, {required bool error}) {
    if (!mounted) return;
    if (error) {
      AppSnackbar.showError(context, message);
    } else {
      AppSnackbar.showSuccess(context, message);
    }
  }

  /// The account is gone and the user signed out: tell them, close the sheet.
  void _onAccountDeleted() {
    if (!mounted) return;
    AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.settingsDeleteAccountSuccess);
    Navigator.of(context).pop();
  }

  Widget _accountTab(AppLocalizations l10n, AccountStrings strings) {
    return AccountTab(
      account: context.read<AccountController>(),
      strings: strings,
      deleteDataBody: l10n.settingsDeleteAllDataDialogBody,
      errorMessage: (error) =>
          error is AccountException || error is ApiException ? accountErrorMessage(error) : strings.failed,
      header: SettingsSubscriptionHeader(
        currentUser: widget.currentUser,
        onOpenPremiumDrawer: ({bool showCta = true}) => showPremiumComparisonDrawer(context, showCta: showCta),
      ),
      onMessage: _showAccountMessage,
      onDataDeleted: widget.onDataDeleted,
      onAccountDeleted: _onAccountDeleted,
      // Firebase holds the sign-in email; the Talivo copy catches up on next sign-in.
      initialEmail: widget.currentUser.email,
      scrollController: widget.scrollController,
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom + 24),
    );
  }

  Widget _saveBar(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Text(_saveError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: Text(l10n.commonCancelButton),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  child: _isSaving
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.commonSaveButton),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strings = l10n.accountStrings;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height =
            widget.scrollController != null ? constraints.maxHeight : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                child: Row(
                  children: [
                    Text(
                      l10n.settingsTitle,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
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
                controller: _tabController,
                labelColor: theme.colorScheme.primary,
                unselectedLabelColor: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                tabs: [
                  Tab(text: l10n.settingsAppSettingsTab),
                  Tab(text: l10n.navProfile),
                  Tab(text: l10n.profileAccountTab),
                ],
              ),
              Flexible(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    SettingsAppTab(
                      nativeLanguageCode: _selectedNativeLanguage,
                      onNativeLanguageChanged: (code) {
                        setState(() => _selectedNativeLanguage = code);
                        return _saveLanguage(
                          native: code,
                          revert: () => _selectedNativeLanguage = widget.currentUser.langNative,
                        );
                      },
                      learningLanguageCode: _selectedLearningLanguage,
                      onLearningLanguageChanged: (code) {
                        setState(() => _selectedLearningLanguage = code);
                        return _saveLanguage(
                          learning: code,
                          revert: () => _selectedLearningLanguage = widget.currentUser.langLearning,
                        );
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
                      onUsernameChanged: _onUsernameChanged,
                      strings: strings,
                    ),
                    _accountTab(l10n, strings),
                  ],
                ),
              ),
              if (_selectedTabIndex == _profileTabIndex) _saveBar(l10n),
            ],
          ),
        );
      },
    );
  }
}
