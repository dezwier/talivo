import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/first_learner_notice.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_strings_l10n.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_tab.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_subscription_header.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Talivo's settings: the shared sheet (lfd_account, learnfromdata
/// shared/account/SPEC.md) with Talivo's App tab, photo and subscription.
class SettingsSheet extends StatefulWidget {
  final User currentUser;
  final ScrollController? scrollController;

  /// After "Delete data" succeeded (e.g. reload the profile's statistics).
  final VoidCallback? onDataDeleted;

  const SettingsSheet({
    super.key,
    required this.currentUser,
    this.scrollController,
    this.onDataDeleted,
  });

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  String? _selectedNativeLanguage;
  String? _selectedLearningLanguage;

  @override
  void initState() {
    super.initState();
    _selectedNativeLanguage = widget.currentUser.langNative;
    _selectedLearningLanguage = widget.currentUser.langLearning;
  }

  /// Saves one of the App tab's languages; [revert] undoes the selection on failure.
  Future<void> _saveLanguage({String? native, String? learning, required VoidCallback revert}) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await Provider.of<AuthProvider>(context, listen: false).updateUserLanguages(native, learning);
    if (!mounted) return;
    if (result['success'] == true) {
      AppSnackbar.showSuccess(context, l10n.settingsSavedSuccessfully);
      final chosen = native ?? learning;
      if (chosen != null) FirstLearnerNotice.languageChosen(context, chosen);
    } else {
      setState(revert);
      AppSnackbar.showError(context, result['message'] as String? ?? l10n.profileFailedToUpdateLanguages);
    }
  }

  void _showMessage(String message, {required bool error}) {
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

  /// Talivo's own errors (an [ApiException]) read as their message too.
  String _errorMessage(Object error, AccountStrings strings) => error is ApiException
      ? error.message
      : accountErrorMessage(error, failed: strings.failed, offline: strings.offline);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strings = l10n.accountStrings;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    return AccountSettingsSheet(
      strings: strings,
      onMessage: _showMessage,
      errorMessage: (error) => _errorMessage(error, strings),
      appTab: SettingsAppTab(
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
      profile: ProfileSettings(
        username: widget.currentUser.username,
        fullName: widget.currentUser.fullName,
        avatar: widget.currentUser.avatar,
        avatarSeed: widget.currentUser.id,
        isUsernameAvailable: accountApi.usernameAvailable,
        // An empty name is left as it is (not sent).
        save: ({username, required fullName, avatar}) => auth.saveProfile(
          username: username,
          fullName: fullName.isEmpty ? null : fullName,
          avatar: avatar,
        ),
        usernameMaxLength: 50,
        fullNameMaxLength: 200,
      ),
      accountTab: AccountTab(
        account: context.read<AccountController>(),
        strings: strings,
        deleteDataBody: l10n.settingsDeleteAllDataDialogBody,
        errorMessage: (error) => _errorMessage(error, strings),
        header: SettingsSubscriptionHeader(
          currentUser: widget.currentUser,
          onOpenPremiumDrawer: ({bool showCta = true}) => showPremiumComparisonDrawer(context, showCta: showCta),
        ),
        onMessage: _showMessage,
        onDataDeleted: widget.onDataDeleted,
        onAccountDeleted: _onAccountDeleted,
        // Firebase holds the sign-in email; the Talivo copy catches up on next sign-in.
        initialEmail: widget.currentUser.email,
        scrollController: widget.scrollController,
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom + 24),
      ),
    );
  }
}
