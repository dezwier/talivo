import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';

void main() {
  group('ConceptFilterSheetPrefs.topicIdsForApi', () {
    const allIds = {1, 2, 3};

    test('all decks plus no-topic omits the topic filter', () {
      expect(
        ConceptFilterSheetPrefs.topicIdsForApi(
          selectedTopicIds: allIds,
          allAvailableTopicIds: allIds,
          includeWithoutTopic: true,
        ),
        isNull,
      );
    });

    test('all decks with no-topic off keeps any-topic cards (empty id list)',
        () {
      expect(
        ConceptFilterSheetPrefs.topicIdsForApi(
          selectedTopicIds: allIds,
          allAvailableTopicIds: allIds,
          includeWithoutTopic: false,
        ),
        isEmpty,
      );
    });

    test('a subset sends those deck ids', () {
      expect(
        ConceptFilterSheetPrefs.topicIdsForApi(
          selectedTopicIds: const {1, 2},
          allAvailableTopicIds: allIds,
          includeWithoutTopic: true,
        ),
        unorderedEquals([1, 2]),
      );
    });

    test('empty available decks is not treated as all', () {
      expect(
        ConceptFilterSheetPrefs.topicIdsForApi(
          selectedTopicIds: const {},
          allAvailableTopicIds: const {},
          includeWithoutTopic: true,
        ),
        isEmpty,
      );
    });
  });

  group('ConceptFilterSheetPrefs.availableTopicIdsForApi', () {
    const allIds = {1, 2, 3};

    test('omits available ids when every deck is selected', () {
      expect(
        ConceptFilterSheetPrefs.availableTopicIdsForApi(
          selectedTopicIds: allIds,
          allAvailableTopicIds: allIds,
        ),
        isNull,
      );
    });

    test('sends visible ids with a selected subset', () {
      expect(
        ConceptFilterSheetPrefs.availableTopicIdsForApi(
          selectedTopicIds: const {1, 2},
          allAvailableTopicIds: allIds,
        ),
        [1, 2, 3],
      );
    });

    test('omits available ids when nothing is selected', () {
      expect(
        ConceptFilterSheetPrefs.availableTopicIdsForApi(
          selectedTopicIds: const {},
          allAvailableTopicIds: allIds,
        ),
        isNull,
      );
    });
  });
}
