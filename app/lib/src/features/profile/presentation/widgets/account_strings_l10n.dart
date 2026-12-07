import 'package:lfd_account/lfd_account.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The texts of the shared Account and Profile tabs in the user's language.
///
/// `{email}`, `{method}` and `{phrase}` stay literal: the tabs fill them in.
extension AccountStringsL10n on AppLocalizations {
  AccountStrings get accountStrings => AccountStrings(
        email: authEmailLabel,
        currentPassword: profileCurrentPassword,
        newPassword: profileNewPassword,
        confirmPassword: profileConfirmNewPassword,
        changeEmail: accountChangeEmail,
        emailSent: profileEmailConfirmationSent('{email}'),
        password: authPasswordLabel,
        addPasswordHint: accountAddPasswordHint,
        changePassword: accountChangePassword,
        addPassword: accountAddPassword,
        passwordsDiffer: authPasswordsDoNotMatch,
        passwordAdded: accountPasswordAdded,
        passwordChanged: accountPasswordChanged,
        signInMethods: profileSignInMethods,
        linkedStatus: accountLinked,
        notLinkedStatus: accountNotLinked,
        link: profileLink,
        add: accountAdd,
        unlink: profileUnlink,
        onlyMethod: accountOnlyMethod,
        linkedNotice: accountMethodLinked('{method}'),
        unlinkedNotice: accountMethodUnlinked('{method}'),
        unlinkTitle: profileUnlinkAccountTitle,
        unlinkBody: profileUnlinkAccountMessage('{method}'),
        dangerZone: accountDangerZone,
        deleteData: accountDeleteData,
        deleteDataTitle: settingsDeleteAllDataDialogTitle,
        dataDeleted: settingsDeleteAllDataSuccess,
        deleteAccount: settingsDeleteAccountButton,
        deleteAccountTitle: settingsDeleteAccountDialogTitle,
        deleteAccountBody: settingsDeleteAccountDialogBody,
        typeToConfirm: accountTypeToConfirm('{phrase}'),
        deleteDataPhrase: settingsDeleteAllDataConfirmHint,
        deleteAccountPhrase: settingsDeleteAccountConfirmHint,
        delete: commonDeleteButton,
        cancel: commonCancelButton,
        failed: accountFailed,
        username: profileUsernameLabel,
        fullName: profileFullNameLabel,
      );
}
