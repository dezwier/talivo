import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/data/kind_suggestion_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';

import '../../support/mock_api.dart';

User _user(int id) => User(
      id: id,
      username: 'tester$id',
      email: 'tester$id@example.com',
      langNative: 'en',
      createdAt: '2026-01-01T00:00:00Z',
    );

KindSuggestion _toPhrases(int id) =>
    KindSuggestion(conceptId: id, term: 'card $id', kind: CardKind.words, suggestedKind: CardKind.sentences);

KindSuggestion _toWords(int id) =>
    KindSuggestion(conceptId: id, term: 'card $id', kind: CardKind.sentences, suggestedKind: CardKind.words);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  test('the service reads the suggestions and sends the answer', () async {
    api.kindSuggestions = [
      {'concept_id': 3, 'term': 'how are you', 'kind': 'words', 'suggested_kind': 'sentences'},
    ];
    const service = KindSuggestionService();

    final suggestion = (await service.list()).single;
    expect(suggestion.conceptId, 3);
    expect(suggestion.term, 'how are you');
    expect(suggestion.kind, CardKind.words);
    expect(suggestion.suggestedKind, CardKind.sentences);

    await service.answer([3, 4], accept: false);
    expect(api.bodiesTo('/concepts/kind-suggestions/answer'), [
      {'concept_ids': [3, 4], 'accept': false},
    ]);
  });

  test('asks on app start of a signed-in user, on sign-in, and forgets on sign-out', () async {
    var server = [_toPhrases(1)];
    Future<List<KindSuggestion>> fetch() async => server;
    final signedIn = AuthProvider()..debugSetCurrentUserForTest(_user(1));
    final atStart = KindSuggestionProvider(signedIn, fetch: fetch);
    await pumpEventQueue();
    expect(atStart.pending.map((s) => s.conceptId), [1], reason: 'a question left over from a closed app');

    final auth = AuthProvider();
    final provider = KindSuggestionProvider(auth, fetch: fetch);
    await pumpEventQueue();
    expect(provider.pending, isEmpty);

    auth.debugSetCurrentUserForTest(_user(1));
    await pumpEventQueue();
    expect(provider.pending.map((s) => s.conceptId), [1]);

    server = [];
    auth.debugSetCurrentUserForTest(null);
    expect(provider.pending, isEmpty);
    atStart.dispose();
    provider.dispose();
  });

  test('an answer takes the cards of one suggested kind and they do not come back', () async {
    final sent = <(List<int>, bool)>[];
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(1));
    final provider = KindSuggestionProvider(
      auth,
      fetch: () async => [_toPhrases(1), _toPhrases(2), _toWords(3)],
      send: (ids, {required accept}) async => sent.add((ids, accept)),
    );
    await pumpEventQueue();

    await provider.answer(CardKind.sentences, accept: true);
    expect(sent.single.$1, [1, 2]);
    expect(sent.single.$2, isTrue);
    expect(provider.pending.map((s) => s.conceptId), [3]);

    await provider.refresh(); // a response that still lists the answered ones
    expect(provider.pending.map((s) => s.conceptId), [3]);
    provider.dispose();
  });

  test('a failed answer keeps the suggestions, and a failed refresh keeps what there is', () async {
    var offline = false;
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(1));
    final provider = KindSuggestionProvider(
      auth,
      fetch: () async => offline ? throw Exception('offline') : [_toPhrases(1)],
      send: (ids, {required accept}) async => throw Exception('offline'),
    );
    await pumpEventQueue();

    await expectLater(provider.answer(CardKind.sentences, accept: true), throwsException);
    expect(provider.pending.map((s) => s.conceptId), [1]);

    offline = true;
    await provider.refresh();
    expect(provider.pending.map((s) => s.conceptId), [1]);
    provider.dispose();
  });
}
