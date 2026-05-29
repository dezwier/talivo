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
