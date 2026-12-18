import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('loads v2 storage key', () async {
    final store = ConceptFilterSheetPrefsStore(
      storageKeyPrefix: 'test_filter_v2_',
    );
    const prefs = ConceptFilterSheetPrefs(
      topicMode: ConceptTopicFilterMode.all,
      topicIds: {},
      includeWithoutTopic: true,
      hasImages: true,
      hasNoImages: true,
      hasAudio: true,
      hasNoAudio: true,
      isComplete: true,
      isIncomplete: true,
      leitnerBins: {1, 2},
      learningStatus: kAllLearningStatuses,
      cardKinds: kAllCardKinds,
      wordTypes: kAllConceptWordTypes,
      learningScriptCodes: {},
    );

    await store.save(
      userId: 7,
      learningLanguageCode: 'nl',
      prefs: prefs,
    );

    final loaded = await store.load(7, 'nl');
    expect(loaded, isNotNull);
    expect(loaded!.topicMode, ConceptTopicFilterMode.all);
    expect(loaded.leitnerBins, {1, 2});
    expect(loaded.cardKinds, kAllCardKinds);
  });

  test('subset with empty topic ids round-trips (no-topic-only)', () {
    const allTopicIds = {1, 2, 3};
    const prefs = ConceptFilterSheetPrefs(
      topicMode: ConceptTopicFilterMode.subset,
      topicIds: <int>{},
      includeWithoutTopic: true,
      hasImages: true,
      hasNoImages: true,
      hasAudio: true,
      hasNoAudio: true,
      isComplete: true,
      isIncomplete: true,
      leitnerBins: {1},
      learningStatus: kAllLearningStatuses,
      cardKinds: kAllCardKinds,
      wordTypes: kAllConceptWordTypes,
      learningScriptCodes: <String>{},
    );

    final restored = ConceptFilterSheetPrefs.fromJson(prefs.toJson());
    expect(restored, isNotNull);
    expect(restored!.topicIds, isEmpty);
    expect(restored.includeWithoutTopic, isTrue);

    final applied = restored.topicIds.intersection(allTopicIds);
    expect(applied, isEmpty);
  });

  test('migrates legacy key then removes it on save', () async {
    final legacyStore = ConceptFilterSheetPrefsStore(
      storageKeyPrefix: 'test_filter_v2_',
      legacyStorageKeyPrefix: 'test_filter_v1_',
    );
    const legacyPrefs = ConceptFilterSheetPrefs(
      topicMode: ConceptTopicFilterMode.subset,
      topicIds: {3},
      includeWithoutTopic: false,
      hasImages: true,
      hasNoImages: false,
      hasAudio: true,
      hasNoAudio: false,
      isComplete: true,
      isIncomplete: false,
      leitnerBins: {1},
      learningStatus: kAllLearningStatuses,
      cardKinds: kAllCardKinds,
      wordTypes: kAllConceptWordTypes,
      learningScriptCodes: {},
    );

    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      'test_filter_v1_9_fr',
      jsonEncode(legacyPrefs.toJson()),
    );

    final loaded = await legacyStore.load(9, 'fr');
    expect(loaded, isNotNull);
    expect(loaded!.topicIds, {3});
    expect(loaded.cardKinds, kAllCardKinds);

    await legacyStore.save(
      userId: 9,
      learningLanguageCode: 'fr',
      prefs: legacyPrefs,
    );
    expect(sp.getString('test_filter_v1_9_fr'), isNull);
    expect(sp.getString('test_filter_v2_9_fr'), isNotNull);
  });

  test('missing card_kinds in stored json defaults to all kinds', () {
    final restored = ConceptFilterSheetPrefs.fromJson({
      'v': 2,
      'topic_mode': 'all',
      'include_without_topic': true,
      'has_images': true,
      'has_no_images': true,
      'has_audio': true,
      'has_no_audio': true,
      'is_complete': true,
      'is_incomplete': true,
      'leitner_bins': [1],
      'learning_status': ['new', 'due', 'practiced', 'graduated'],
      'learning_script_codes': <String>[],
    });
    expect(restored, isNotNull);
    expect(restored!.cardKinds, kAllCardKinds);
    expect(restored.wordTypes, kAllConceptWordTypes);
  });

  test('words-only card kinds round-trip', () {
    const prefs = ConceptFilterSheetPrefs(
      topicMode: ConceptTopicFilterMode.all,
      topicIds: {},
      includeWithoutTopic: true,
      hasImages: true,
      hasNoImages: true,
      hasAudio: true,
      hasNoAudio: true,
      isComplete: true,
      isIncomplete: true,
      leitnerBins: {1},
      learningStatus: kAllLearningStatuses,
      cardKinds: {'words'},
      wordTypes: kAllConceptWordTypes,
      learningScriptCodes: {},
    );
    final restored = ConceptFilterSheetPrefs.fromJson(prefs.toJson());
    expect(restored, isNotNull);
    expect(restored!.cardKinds, {'words'});
  });

  test('a saved word type subset no longer applies; missing json is all POS', () {
    const prefs = ConceptFilterSheetPrefs(
      topicMode: ConceptTopicFilterMode.all,
      topicIds: {},
      includeWithoutTopic: true,
      hasImages: true,
      hasNoImages: true,
      hasAudio: true,
      hasNoAudio: true,
      isComplete: true,
      isIncomplete: true,
      leitnerBins: {1},
      learningStatus: kAllLearningStatuses,
      cardKinds: kAllCardKinds,
      wordTypes: {'noun', 'verb'},
      learningScriptCodes: {},
    );
    final restored = ConceptFilterSheetPrefs.fromJson(prefs.toJson());
    expect(restored, isNotNull);
    expect(restored!.wordTypes, kAllConceptWordTypes);

    final missing = ConceptFilterSheetPrefs.fromJson({
      'v': 2,
      'topic_mode': 'all',
      'include_without_topic': true,
      'has_images': true,
      'has_no_images': true,
      'has_audio': true,
      'has_no_audio': true,
      'is_complete': true,
      'is_incomplete': true,
      'leitner_bins': [1],
      'learning_status': ['new', 'due', 'practiced', 'graduated'],
      'card_kinds': ['words', 'sentences'],
      'learning_script_codes': <String>[],
    });
    expect(missing, isNotNull);
    expect(missing!.wordTypes, kAllConceptWordTypes);
  });
}
