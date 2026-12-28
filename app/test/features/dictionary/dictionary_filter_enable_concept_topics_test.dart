import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_filter_controller.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_filter_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

void main() {
  group('DictionaryFilterController.enableFiltersForConceptTopics', () {
    late DictionaryFilterController controller;

    setUp(() {
      controller = DictionaryFilterController(AuthProvider(), kind: CardKind.words);
    });

    test('enables no-topic chip when concept has no decks', () {
      controller.batchUpdateFilters(
        topicIds: {1, 2},
        showLemmasWithoutTopic: false,
      );

      final changed = controller.enableFiltersForConceptTopics(
        topicIds: const {},
        hasNoTopic: true,
      );

      expect(changed, isTrue);
      expect(controller.showLemmasWithoutTopic, isTrue);
      expect(controller.selectedTopicIds, {1, 2});
    });

    test('adds missing topic ids without disabling no-topic', () {
      controller.batchUpdateFilters(
        topicIds: {1},
        showLemmasWithoutTopic: true,
      );

      final changed = controller.enableFiltersForConceptTopics(
        topicIds: {2, 3},
        hasNoTopic: false,
      );

      expect(changed, isTrue);
      expect(controller.selectedTopicIds, {1, 2, 3});
      expect(controller.showLemmasWithoutTopic, isTrue);
    });

    test('absorbNewlyIntroducedTopicIds unions only brand-new decks', () {
      controller.batchUpdateFilters(
        topicIds: {1, 2},
        showLemmasWithoutTopic: false,
      );

      final changed = controller.absorbNewlyIntroducedTopicIds(
        {1, 2, 3},
        previouslyAvailable: {1, 2},
      );

      expect(changed, isTrue);
      expect(controller.selectedTopicIds, {1, 2, 3});
    });

    test('a deck just followed is on, also in a subset (A1.1 + A1.2)', () {
      controller.batchUpdateFilters(
        topicIds: {1},
        showLemmasWithoutTopic: false,
      );

      final changed = controller.absorbNewlyIntroducedTopicIds(
        {1, 2, 3},
        previouslyAvailable: {1, 2},
      );

      expect(changed, isTrue);
      expect(controller.selectedTopicIds, {1, 3});
    });

    test('a screen of one deck does not take in new decks', () {
      controller.batchUpdateFilters(
        topicIds: {1},
        showLemmasWithoutTopic: false,
      );

      final changed = controller.absorbNewlyIntroducedTopicIds(
        {1, 2, 3},
        previouslyAvailable: {1, 2},
        singleTopic: true,
      );

      expect(changed, isFalse);
      expect(controller.selectedTopicIds, {1});
    });

    test('no-op when filters already cover the concept', () {
      controller.batchUpdateFilters(
        topicIds: {5},
        showLemmasWithoutTopic: true,
      );

      final changed = controller.enableFiltersForConceptTopics(
        topicIds: {5},
        hasNoTopic: true,
      );

      expect(changed, isFalse);
      expect(controller.selectedTopicIds, {5});
      expect(controller.showLemmasWithoutTopic, isTrue);
    });
  });

  group('the fixed kind', () {
    test('is what the API is asked for, also after a reset', () {
      final controller = DictionaryFilterController(AuthProvider(), kind: CardKind.sentences);
      expect(controller.getEffectiveCardKinds(), 'sentences');
      expect(controller.selectedCardKinds, {'sentences'});

      controller.resetFiltersToDefault();
      expect(controller.getEffectiveCardKinds(), 'sentences');
    });

    test('without one (Learn) both kinds are asked for', () {
      final controller = LearnFilterController(AuthProvider());
      expect(controller.getEffectiveCardKinds(), isNull);
      expect(controller.selectedCardKinds, kAllCardKinds);
    });
  });
}
