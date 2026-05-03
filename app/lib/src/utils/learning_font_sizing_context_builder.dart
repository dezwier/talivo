import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';

/// Builds [LearningFontSizingContext] from session codes using cached
/// `/languages/{code}/scripts` payloads (see `language_script` on the API).
LearningFontSizingContext? learningFontSizingContextFromSessionCodes({
  required String? sessionLearningLanguageCode,
  required String? sessionNativeLanguageCode,
}) {
  final learn = sessionLearningLanguageCode?.trim().toLowerCase();
  if (learn == null || learn.isEmpty) return null;
  final native = sessionNativeLanguageCode?.trim().toLowerCase();
  final nativeNorm = (native != null && native.isNotEmpty) ? native : null;
  return LearningFontSizingContext(
    sessionLearningLanguageCode: learn,
    sessionNativeLanguageCode: nativeNorm,
    learningLanguageScripts:
        FilterSheetResourceCache.instance.peekLanguageScripts(learn),
    nativeLanguageScripts: nativeNorm != null
        ? FilterSheetResourceCache.instance.peekLanguageScripts(nativeNorm)
        : null,
  );
}
