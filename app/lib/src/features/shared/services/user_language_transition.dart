class UserLanguageTransition {
  const UserLanguageTransition({
    required this.wasLoggedOut,
    required this.isNowLoggedIn,
    required this.userSwitched,
    required this.sameUser,
    required this.languagesChangedForSameUser,
  });

  final bool wasLoggedOut;
  final bool isNowLoggedIn;
  final bool userSwitched;
  final bool sameUser;
  final bool languagesChangedForSameUser;
}

/// Shared token guard used by screens that run async language-switch pipelines.
/// A new token invalidates all older in-flight steps.
class UserLanguageSwitchCoordinator {
  int _activeToken = 0;

  int beginSwitch() {
    _activeToken += 1;
    return _activeToken;
  }

  bool isCurrent(int token) => token == _activeToken;
}

UserLanguageTransition detectUserLanguageTransition({
  required int? previousUserId,
  required int? currentUserId,
  required String? previousLangNative,
  required String? previousLangLearning,
  required String? currentLangNative,
  required String? currentLangLearning,
}) {
  final wasLoggedOut = previousUserId == null;
  final isNowLoggedIn = currentUserId != null;
  final userSwitched =
      previousUserId != null &&
      currentUserId != null &&
      previousUserId != currentUserId;
  final sameUser = currentUserId != null && currentUserId == previousUserId;
  final languagesChangedForSameUser = sameUser &&
      (currentLangNative != previousLangNative ||
          currentLangLearning != previousLangLearning);
  return UserLanguageTransition(
    wasLoggedOut: wasLoggedOut,
    isNowLoggedIn: isNowLoggedIn,
    userSwitched: userSwitched,
    sameUser: sameUser,
    languagesChangedForSameUser: languagesChangedForSameUser,
  );
}
