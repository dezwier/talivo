import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

PairedDictionaryItem _card({List<int> decks = const [1]}) => PairedDictionaryItem(
      conceptId: 4,
      userId: 7,
      kind: CardKind.words,
      conceptTerm: 'house',
      cards: const [],
      topics: [
        for (final id in decks) {'id': id, 'name': 'deck $id', 'icon': null},
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  MockApi();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a cleared description or attribution is sent as "" (the API clears it)', () {
    expect(EditConceptController.editedField('', 'A small house'), '');
    expect(EditConceptController.editedField('   ', 'Photo: Ann'), '');
  });

  test('a changed field is sent trimmed', () {
    expect(EditConceptController.editedField('  A big house ', 'A small house'),
        'A big house');
    expect(EditConceptController.editedField('New', null), 'New');
  });

  test('an unchanged field is left out', () {
    expect(EditConceptController.editedField('A small house ', 'A small house'),
        isNull);
    expect(EditConceptController.editedField('', null), isNull);
    expect(EditConceptController.editedField(' ', ''), isNull);
  });

  group('controller', () {
    Future<EditConceptController> controllerFor(PairedDictionaryItem item) async {
      final auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
      final decks = [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'My sentences', CardKind.sentences)];
      final topics = TopicsProvider(auth, fetchTopics: ({int? userId}) async => decks);
      addTearDown(topics.dispose);
      await Future<void>.delayed(Duration.zero);
      final controller = EditConceptController(item: item, topicsProvider: topics, authProvider: auth);
      addTearDown(controller.dispose);
      return controller;
    }

    test('offers only the decks of the chosen subject', () async {
      final controller = await controllerFor(_card());
      expect(controller.topics.map((t) => t.id), [1]);
      expect(controller.kindToMoveTo, isNull);

      controller.setKind(CardKind.sentences);

      expect(controller.topics.map((t) => t.id), [2]);
      expect(controller.selectedTopics, isEmpty);
      expect(controller.kindToMoveTo, CardKind.sentences);

      controller.setKind(CardKind.words);
      expect(controller.selectedTopics.map((t) => t.id), [1]);
      expect(controller.kindToMoveTo, isNull);
    });

    test('each subject keeps the decks picked for it', () async {
      final auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
      final decks = [
        ownDeck(1, 'My words', CardKind.words),
        ownDeck(3, 'More words', CardKind.words),
        ownDeck(2, 'My sentences', CardKind.sentences),
      ];
      final topics = TopicsProvider(auth, fetchTopics: ({int? userId}) async => decks);
      addTearDown(topics.dispose);
      await Future<void>.delayed(Duration.zero);
      final controller = EditConceptController(item: _card(), topicsProvider: topics, authProvider: auth);
      addTearDown(controller.dispose);

      controller.toggleTopic(decks[1]); // unsaved
      controller.setKind(CardKind.sentences);
      controller.toggleTopic(decks[2]);
      controller.setKind(CardKind.words);
      expect(controller.selectedTopics.map((t) => t.id), [1, 3]);

      controller.setKind(CardKind.sentences);
      expect(controller.selectedTopics.map((t) => t.id), [2]);
    });

    test('after a move no old deck is sent back', () async {
      // Deck 8 is not one the user can pick, so it is kept on save.
      final controller = await controllerFor(_card(decks: [1, 8]));
      expect(controller.preservedTopicIds, [8]);

      controller.setKind(CardKind.sentences);
      controller.markMoved();

      expect(controller.preservedTopicIds, isEmpty);
      expect(controller.kindToMoveTo, isNull);
    });
  });
}
