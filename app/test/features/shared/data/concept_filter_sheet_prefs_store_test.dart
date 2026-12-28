import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';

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
      'card_kinds': ['words', 'sentences'],
      'learning_script_codes': <String>[],
    });
    expect(missing, isNotNull);
    expect(missing!.wordTypes, kAllConceptWordTypes);
  });

  group('per kind', () {
    ConceptFilterSheetPrefs subset(Set<int> topicIds) => ConceptFilterSheetPrefs.fromJson({
          'v': 2,
          'topic_mode': 'subset',
          'topic_ids': topicIds.toList(),
        })!;

    test('Words keeps the keys there were, Phrases has its own', () async {
      final sp = await SharedPreferences.getInstance();
      const keys = {
        ConceptFilterSheetPrefsScope.learn: 'learn_filter_sheet_v2_7_it',
        ConceptFilterSheetPrefsScope.cards: 'cards_filter_sheet_v1_7_it',
      };
      for (final MapEntry(key: scope, value: key) in keys.entries) {
        final words = ConceptFilterSheetPrefsStore.forScope(scope, kind: CardKind.words);
        final sentences = ConceptFilterSheetPrefsStore.forScope(scope, kind: CardKind.sentences);
        await sp.setString(key, jsonEncode(subset({1}).toJson()));
        expect((await words.load(7, 'it'))!.topicIds, {1});
        expect(await sentences.load(7, 'it'), isNull);

        await sentences.save(userId: 7, learningLanguageCode: 'it', prefs: subset({3}));
        expect(sp.getString('${key}_sentences'), isNotNull);
        expect((await words.load(7, 'it'))!.topicIds, {1});
        expect((await sentences.load(7, 'it'))!.topicIds, {3});
      }
    });

    test('Phrases does not take over the oldest Learn filter', () async {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('learn_topic_filter_v1_7_it', jsonEncode({'mode': 'subset', 'topic_ids': [1]}));
      Future<ConceptFilterSheetPrefs?> load(CardKind kind) =>
          ConceptFilterSheetPrefsStore.forScope(ConceptFilterSheetPrefsScope.learn, kind: kind).load(7, 'it');
      expect((await load(CardKind.words))!.topicIds, {1});
      expect(await load(CardKind.sentences), isNull);
    });

    test('a followed deck is on in the filters of its own kind only', () async {
      ConceptFilterSheetPrefsStore store(ConceptFilterSheetPrefsScope scope, CardKind kind) =>
          ConceptFilterSheetPrefsStore.forScope(scope, kind: kind);
      for (final scope in ConceptFilterSheetPrefsScope.values) {
        for (final kind in CardKind.values) {
          await store(scope, kind).save(userId: 7, learningLanguageCode: 'it', prefs: subset({1}));
        }
      }

      await selectFollowedDeckInSavedFilters(
        userId: 7,
        learningLanguageCode: 'it',
        topicId: 5,
        kind: CardKind.sentences,
      );

      for (final scope in ConceptFilterSheetPrefsScope.values) {
        expect((await store(scope, CardKind.words).load(7, 'it'))!.topicIds, {1});
        expect((await store(scope, CardKind.sentences).load(7, 'it'))!.topicIds, {1, 5});
      }
    });
  });
}
