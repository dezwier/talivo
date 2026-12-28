import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_push_route.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

void main() {
  test('a Course notification opens Learn in Theory mode', () {
    for (final type in ['course', 'course_due']) {
      final target = appHomePushTarget(type);
      expect(target?.tab, AppHomeTabIndex.learn, reason: type);
      expect(target?.mode, StudyMode.theory, reason: type);
    }
  });

  test('cards due opens Learn in Vocabulary mode (the vocabulary cards are due)', () {
    final target = appHomePushTarget('cards_due');
    expect(target?.tab, AppHomeTabIndex.learn);
    expect(target?.mode, StudyMode.vocabulary);
  });

  test('cards due opens the subject that has due cards, Words when both or neither do', () {
    for (final (words, sentences, mode) in [
      ('0', '12', StudyMode.phrases),
      (0, 12, StudyMode.phrases), // the bell's
      ('3', '9', StudyMode.vocabulary),
      ('12', '0', StudyMode.vocabulary),
      ('0', '0', StudyMode.vocabulary),
      (null, null, StudyMode.vocabulary), // an API from before the counts
      ('x', '12', StudyMode.vocabulary),
    ]) {
      final target = appHomePushTarget('cards_due', {'due_words_count': words, 'due_sentences_count': sentences});
      expect(target?.tab, AppHomeTabIndex.learn, reason: '$words $sentences');
      expect(target?.mode, mode, reason: '$words $sentences');
    }
  });

  test('other notifications open no tab here', () {
    expect(appHomePushTarget('daily_reminder'), isNull);
    expect(appHomePushTarget('topic_share_request_new'), isNull);
    expect(appHomePushTarget(''), isNull);
    expect(appHomePushTarget('theory_cards_due'), isNull, reason: 'only course types; settle names with the API');
  });
}
