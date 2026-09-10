import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/dismiss_modal_overlays.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/domain/filter_config.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

void main() {
  group('LearnFilterController no-topic selection', () {
    late LearnFilterController controller;

    setUp(() {
      controller = LearnFilterController(AuthProvider());
    });

    test('empty selectedTopicIds returns empty effective list (not all topics)',
        () {
      controller.batchUpdateFilters(
        topicIds: <int>{},
        showLemmasWithoutTopic: true,
      );

      expect(controller.selectedTopicIds, isEmpty);
      expect(controller.showLemmasWithoutTopic, isTrue);
      expect(controller.getEffectiveTopicIds(), isEmpty);
    });

    test('subset selection returns only chosen topic ids', () {
      controller.batchUpdateFilters(
        topicIds: {10, 20},
        showLemmasWithoutTopic: false,
      );

      expect(controller.getEffectiveTopicIds(), unorderedEquals([10, 20]));
    });
  });

  group('ConceptFilterSheetPrefs no-topic-only', () {
    test('snapshot stores subset with empty topicIds when only no-topic is on',
        () {
      final prefs = ConceptFilterSheetPrefs.snapshot(
        selectedTopicIds: const <int>{},
        allAvailableTopicIds: const {1, 2, 3},
        includeWithoutTopic: true,
        hasImages: true,
        hasNoImages: true,
        hasAudio: true,
        hasNoAudio: true,
        isComplete: true,
        isIncomplete: true,
        leitnerBins: const {1, 2},
        learningStatus: Set<String>.from(kAllLearningStatuses),
        cardKinds: Set<String>.from(kAllCardKinds),
        wordTypes: Set<String>.from(kAllConceptWordTypes),
        learningScriptCodes: const <String>{},
      );

      expect(prefs.topicMode, ConceptTopicFilterMode.subset);
      expect(prefs.topicIds, isEmpty);
      expect(prefs.includeWithoutTopic, isTrue);
    });

    test('round-trip restores empty topicIds subset (no-topic-only)', () {
      final original = ConceptFilterSheetPrefs.snapshot(
        selectedTopicIds: const <int>{},
        allAvailableTopicIds: const {1, 2},
        includeWithoutTopic: true,
        hasImages: true,
        hasNoImages: true,
        hasAudio: true,
        hasNoAudio: true,
        isComplete: true,
        isIncomplete: true,
        leitnerBins: const {1},
        learningStatus: const {'new'},
        cardKinds: const {'words'},
        wordTypes: Set<String>.from(kAllConceptWordTypes),
        learningScriptCodes: const <String>{},
      );

      final restored = ConceptFilterSheetPrefs.fromJson(original.toJson());
      expect(restored, isNotNull);
      expect(restored!.topicMode, ConceptTopicFilterMode.subset);
      expect(restored.topicIds, isEmpty);
      expect(restored.includeWithoutTopic, isTrue);
    });

    test(
        'restored subset with empty ids stays empty after intersecting available',
        () {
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
        learningStatus: {'new'},
        cardKinds: {'sentences'},
        wordTypes: {'noun'},
        learningScriptCodes: <String>{},
      );

      final applied = prefs.topicIds.intersection(allTopicIds);
      expect(applied, isEmpty);
    });
  });

  group('consumeSuppressModalDismissSideEffects', () {
    test('returns false when not armed for lesson start', () {
      expect(consumeSuppressModalDismissSideEffects(), isFalse);
    });
  });

  group('FilterConfig topic_ids encoding', () {
    test('empty topic list serializes as empty string for API', () {
      const config = FilterConfig(
        userId: 42,
        topicIds: '',
        includeWithoutTopic: true,
      );

      expect(config.toJson()['topic_ids'], '');
      expect(config.toJson()['include_without_topic'], isTrue);
    });

    test('null topicIds omitted from JSON (legacy all-topics path)', () {
      const config = FilterConfig(
        userId: 42,
        includeWithoutTopic: false,
      );

      expect(config.toJson().containsKey('topic_ids'), isFalse);
    });

    test('availableTopicIds serializes when set', () {
      const config = FilterConfig(
        userId: 42,
        topicIds: '1,2',
        availableTopicIds: '1,2,3',
        includeWithoutTopic: true,
      );

      expect(config.toJson()['topic_ids'], '1,2');
      expect(config.toJson()['available_topic_ids'], '1,2,3');
    });
  });
}
