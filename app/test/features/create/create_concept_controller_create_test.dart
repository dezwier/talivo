import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

import '../../support/mock_api.dart';

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  @override
  final User? currentUser = User(
    id: 7,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    langLearning: 'it',
    createdAt: '2026-01-01T00:00:00Z',
  );

  @override
  bool get isLoggedIn => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTopics extends ChangeNotifier implements TopicsProvider {
  @override
  List<Topic> topics = [];

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLanguages extends ChangeNotifier implements LanguagesProvider {
  @override
  List<Language> get languages => const [];

  @override
  bool get isLoading => false;

  @override
  bool get isInitialized => true;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _inputs = [
  CardCreateInput(term: 'one'),
  CardCreateInput(term: 'two'),
  CardCreateInput(term: 'three'),
];

void main() {
  final api = MockApi();
  late List<String> created;

  CreateConceptController controller({
    required CreateConceptCall createConcept,
    GenerateCardsCall? generateCards,
    CardKind kind = CardKind.words,
    _FakeTopics? topics,
  }) {
    final c = CreateConceptController(
      _FakeAuth(),
      topics ?? _FakeTopics(),
      _FakeLanguages(),
      kind: kind,
      createConcept: createConcept,
      generateCards: generateCards ??
          ({required conceptIds, required languages}) async =>
              {'success': false},
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    created = [];
    api.reset();
    SharedPreferences.setMockInitialValues({});
  });

  test('a batch that fails partway keeps the failure and says how many were made',
      () async {
    final c = controller(
      createConcept: ({
        required term,
        description,
        attribution,
        topicIds,
        userId,
        photoCreatedAt,
        required kind,
      }) async {
        created.add(term);
        if (term == 'two') return {'success': false, 'message': 'Limit reached'};
        return {
          'success': true,
          'data': {'concept': {'id': 10 + created.length}},
        };
      },
    );

    final result = await c.createConcepts(_inputs);

    expect(created, ['one', 'two'], reason: 'stops at the first failure');
    expect(result.success, isTrue);
    expect(result.createdCount, 1);
    expect(result.conceptIds, [11]);
    expect(result.message, 'Limit reached');
    expect(c.isCreatingConcept, isFalse);
  });

  test('a full batch reports every card created and no message', () async {
    final c = controller(
      createConcept: ({
        required term,
        description,
        attribution,
        topicIds,
        userId,
        photoCreatedAt,
        required kind,
      }) async {
        created.add(term);
        return {
          'success': true,
          'data': {'concept': {'id': created.length}},
        };
      },
    );

    final result = await c.createConcepts(_inputs);

    expect(result.success, isTrue);
    expect(result.createdCount, 3);
    expect(result.message, isNull);
  });

  test('cards whose lemmas could not be requested come back with a warning that says why',
      () async {
    final c = controller(
      createConcept: ({
        required term,
        description,
        attribution,
        topicIds,
        userId,
        photoCreatedAt,
        required kind,
      }) async {
        created.add(term);
        return {
          'success': true,
          'data': {'concept': {'id': created.length}},
        };
      },
      generateCards: ({required conceptIds, required languages}) async =>
          {'success': false, 'message': 'This request did not come from the official app.'},
    );

    final result = await c.createConcepts(_inputs);

    expect(result.success, isTrue, reason: 'the cards exist');
    expect(result.conceptIds, [1, 2, 3]);
    expect(result.message, isNull, reason: 'no card failed to be created');
    expect(result.warningMessage, contains('could not be generated'));
    expect(result.warningMessage, contains('This request did not come from the official app.'));
  });

  test('a second create while one runs does nothing, until card setup has started',
      () async {
    final createGate = Completer<void>();
    final generateGate = Completer<Map<String, dynamic>>();
    final c = controller(
      createConcept: ({
        required term,
        description,
        attribution,
        topicIds,
        userId,
        photoCreatedAt,
        required kind,
      }) async {
        created.add(term);
        await createGate.future;
        return {
          'success': true,
          'data': {'concept': {'id': created.length}},
        };
      },
      generateCards: ({required conceptIds, required languages}) =>
          generateGate.future,
    );

    final first = c.createConcepts(const [CardCreateInput(term: 'one')]);
    expect(c.isCreatingConcept, isTrue, reason: 'set before any await');

    final second =
        await c.createConcepts(const [CardCreateInput(term: 'one')]);
    expect(second.success, isFalse);
    expect(second.alreadyInProgress, isTrue);

    createGate.complete();
    await pumpEventQueue();
    expect(c.isCreatingConcept, isTrue,
        reason: 'still creating while card setup is requested');
    final third =
        await c.createConcepts(const [CardCreateInput(term: 'one')]);
    expect(third.alreadyInProgress, isTrue);

    generateGate.complete({'success': false});
    final result = await first;
    expect(result.success, isTrue);
    expect(c.isCreatingConcept, isFalse);
    expect(created, ['one'], reason: 'the card was created once');
  });

  for (final kind in CardKind.values) {
    test('a card made in ${kind.name} is sent as one of ${kind.name}', () async {
      final sent = <CardKind>[];
      final c = controller(
        kind: kind,
        createConcept: ({
          required term,
          description,
          attribution,
          topicIds,
          userId,
          photoCreatedAt,
          required kind,
        }) async {
          sent.add(kind);
          return {
            'success': true,
            'data': {'concept': {'id': sent.length}},
          };
        },
      );

      await c.createConcepts(const [CardCreateInput(term: 'one')]);

      expect(sent, [kind]);
    });
  }

  test('the decks to choose from are of the kind, and a deck moved away is deselected', () {
    Topic deck(int id, CardKind kind) =>
        Topic(id: id, name: 'Deck $id', createdByUserId: 7, wordType: kind.apiValue);
    final topics = _FakeTopics()
      ..topics = [deck(1, CardKind.words), deck(2, CardKind.sentences), deck(3, CardKind.words)];
    final c = controller(
      topics: topics,
      createConcept: ({
        required term,
        description,
        attribution,
        topicIds,
        userId,
        photoCreatedAt,
        required kind,
      }) async =>
          {'success': false},
    );

    expect(c.topics.map((t) => t.id), [1, 3]);

    c.setSelectedTopics([topics.topics.first, topics.topics.last]);
    topics.topics = [deck(1, CardKind.sentences), deck(3, CardKind.words)];
    topics.notifyListeners();

    expect(c.selectedTopics.map((t) => t.id), [3]);
    expect(c.topics.map((t) => t.id), [3]);
  });

  for (final finished in [true, false]) {
    testWidgets('says that card setup ${finished ? 'finished' : 'timed out'}', (tester) async {
        api.setupComplete = finished;
        var settled = 0;
        final c = controller(
          createConcept: ({
            required term,
            description,
            attribution,
            topicIds,
            userId,
            photoCreatedAt,
            required kind,
          }) async =>
              {
            'success': true,
            'data': {'concept': {'id': 1}},
          },
          generateCards: ({required conceptIds, required languages}) async => {'success': true},
        )..onCardSetupSettled = () => settled++;

        unawaited(c.createConcepts(const [CardCreateInput(term: 'one')]));
        await tester.pump(const Duration(milliseconds: 600));
        expect(settled, finished ? 1 : 0);
        await tester.pump(const Duration(minutes: 3));
        expect(settled, 1);
    });
  }
}
