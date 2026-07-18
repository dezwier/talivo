import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

/// Whether [user]'s native/learning languages are in the enabled catalog.
bool userLanguagesAreEnabled({
  required User user,
  required List<Language> enabledLanguages,
}) {
  if (enabledLanguages.isEmpty) return true;
  final codes = enabledLanguages.map((language) => language.code).toSet();
  if (user.langNative.isNotEmpty && !codes.contains(user.langNative)) {
    return false;
  }
  final learning = user.langLearning;
  if (learning != null && learning.isNotEmpty && !codes.contains(learning)) {
    return false;
  }
  return true;
}

/// Whether the app shell should block [user] on language setup.
///
/// Existing users with a newly disabled language may finish an active lesson
/// before being asked to choose another language. Users who have never
/// completed language setup are always gated.
bool shouldGateUserForLanguageSetup({
  required User user,
  required List<Language> enabledLanguages,
  required bool catalogInitialized,
  required bool isLessonActive,
}) {
  if (user.needsLanguageSetup) return true;
  if (isLessonActive || !catalogInitialized || enabledLanguages.isEmpty) {
    return false;
  }
  return !userLanguagesAreEnabled(
    user: user,
    enabledLanguages: enabledLanguages,
  );
}
