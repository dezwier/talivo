import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

/// Where a tapped notification of [type] opens: a tab, in a mode. Null when it opens no tab (a
/// sheet or a drawer, or nothing).
///
/// Cards due opens Learn on Words (the count takes in phrases too). A Course (theory) notification opens
/// what the Course tab was: Learn in Theory mode.
({int tab, StudyMode mode})? appHomePushTarget(String type) {
  if (type == 'cards_due') return (tab: AppHomeTabIndex.learn, mode: StudyMode.vocabulary);
  // The API sends no Course push yet; its type is to start with `course` when it does.
  if (type == 'course' || type.startsWith('course_')) {
    return (tab: AppHomeTabIndex.learn, mode: StudyMode.theory);
  }
  return null;
}
