import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// Where a tapped notification of [type], with its [data], opens: a tab, in a mode. Null when it
/// opens no tab (a sheet or a drawer, or nothing).
///
/// Cards due opens Learn on the subject that has them. A Course (theory) notification opens what
/// the Course tab was: Learn in Theory mode.
({int tab, StudyMode mode})? appHomePushTarget(String type, [Map<String, dynamic>? data]) {
  if (type == 'cards_due') return (tab: AppHomeTabIndex.learn, mode: _cardsDueMode(data));
  // The API sends no Course push yet; its type is to start with `course` when it does.
  if (type == 'course' || type.startsWith('course_')) {
    return (tab: AppHomeTabIndex.learn, mode: StudyMode.theory);
  }
  return null;
}

/// Phrases when only phrases are due, else Words. The counts are text in a push and numbers in
/// the bell; an older API sends none.
StudyMode _cardsDueMode(Map<String, dynamic>? data) {
  int? count(String key) => int.tryParse('${data?[key]}');
  final onlyPhrases = count('due_words_count') == 0 && (count('due_sentences_count') ?? 0) > 0;
  return onlyPhrases ? StudyMode.phrases : StudyMode.vocabulary;
}
