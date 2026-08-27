import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';

void main() {
  group('ConceptFilterSheetPrefs.isTopicFilterUnrestricted', () {
    const allIds = {1, 2, 3};

    test('all decks plus no-topic omits the topic filter', () {
      expect(
        ConceptFilterSheetPrefs.isTopicFilterUnrestricted(
          selectedTopicIds: allIds,
          allAvailableTopicIds: allIds,
          includeWithoutTopic: true,
        ),
        isTrue,
      );
    });

    test('all decks without no-topic still filters', () {
      expect(
        ConceptFilterSheetPrefs.isTopicFilterUnrestricted(
          selectedTopicIds: allIds,
          allAvailableTopicIds: allIds,
          includeWithoutTopic: false,
        ),
        isFalse,
      );
    });

    test('a subset is never unrestricted', () {
      expect(
        ConceptFilterSheetPrefs.isTopicFilterUnrestricted(
          selectedTopicIds: const {1, 2},
          allAvailableTopicIds: allIds,
          includeWithoutTopic: true,
        ),
        isFalse,
      );
    });

    test('empty available decks is not unrestricted', () {
      expect(
        ConceptFilterSheetPrefs.isTopicFilterUnrestricted(
          selectedTopicIds: const {},
          allAvailableTopicIds: const {},
          includeWithoutTopic: true,
        ),
        isFalse,
      );
    });
  });
}
