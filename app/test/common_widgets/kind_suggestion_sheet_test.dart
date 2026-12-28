import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/kind_suggestion_listener.dart';
import 'package:archipelago/src/common_widgets/kind_suggestion_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';

import '../support/pump_app.dart';

final _user = User(
  id: 1,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  createdAt: '2026-01-01T00:00:00Z',
);

KindSuggestion _card(int id, String term, CardKind suggested) => KindSuggestion(
      conceptId: id,
      term: term,
      kind: suggested == CardKind.words ? CardKind.sentences : CardKind.words,
      suggestedKind: suggested,
    );

void main() {
  late List<KindSuggestion> server;
  late List<(List<int>, bool)> sent;
  late List<String> moved;
  late bool offline;
  late KindSuggestionProvider suggestions;
  late UserCardsDataRefreshNotifier userCards;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = [];
    sent = [];
    moved = [];
    offline = false;
  });

  Future<void> pump(WidgetTester tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user);
    final store = CardProcessingStore();
    final bridge = PendingCardsRefreshBridge(store);
    for (final kind in CardKind.values) {
      bridge.attach(
        kind,
        PendingCardsListCallbacks(
          onConceptReady: (_) async {},
          onConceptPartialUpdate: (_) async {},
          onRegisterPendingChrome: (_) {},
          onCardsMoved: () async => moved.add(kind.name),
        ),
      );
    }
    userCards = UserCardsDataRefreshNotifier();
    suggestions = KindSuggestionProvider(
      auth,
      fetch: () async => server,
      send: (ids, {required accept}) async {
        if (offline) throw Exception('offline');
        sent.add((ids, accept));
      },
    );
    await pumpLocalizedApp(
      tester,
      const KindSuggestionListener(),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<KindSuggestionProvider>.value(value: suggestions),
        ChangeNotifierProvider<PendingCardsRefreshBridge>.value(value: bridge),
        ChangeNotifierProvider<UserCardsDataRefreshNotifier>.value(value: userCards),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('with nothing pending no sheet opens', (tester) async {
    await pump(tester);
    expect(find.byType(KindSuggestionSheet), findsNothing);
  });

  testWidgets('"Move to Phrases" moves every card the sheet names and reloads both lists', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences), _card(2, 'see you soon', CardKind.sentences)];
    await pump(tester);

    expect(find.text('2 of these look like sentences'), findsOneWidget);
    expect(find.text('how are you'), findsOneWidget);
    expect(find.text('see you soon'), findsOneWidget);
    expect(find.text('Keep here'), findsOneWidget);
    server = [];

    await tester.tap(find.text('Move to Phrases'));
    await tester.pumpAndSettle();

    expect(sent.single.$1, [1, 2]);
    expect(sent.single.$2, isTrue);
    expect(suggestions.pending, isEmpty);
    expect(moved, ['words', 'sentences']);
    expect(userCards.generation, 1);
    expect(find.byType(KindSuggestionSheet), findsNothing);
  });

  testWidgets('"Keep here" declines and reloads nothing', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences)];
    await pump(tester);
    expect(find.text('This looks like a sentence'), findsOneWidget);

    await tester.tap(find.text('Keep here'));
    await tester.pumpAndSettle();

    expect(sent.single.$2, isFalse);
    expect(suggestions.pending, isEmpty);
    expect(moved, isEmpty);
    expect(userCards.generation, 0);
  });

  testWidgets('suggestions toward both kinds show as two sheets, one after the other', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences), _card(2, 'dog', CardKind.words)];
    await pump(tester);

    expect(find.byType(KindSuggestionSheet), findsOneWidget);
    expect(find.text('how are you'), findsOneWidget);
    expect(find.text('dog'), findsNothing);
    await tester.tap(find.text('Keep here'));
    await tester.pumpAndSettle();

    expect(find.byType(KindSuggestionSheet), findsOneWidget);
    expect(find.text('This looks like a word'), findsOneWidget);
    await tester.tap(find.text('Move to Words'));
    await tester.pumpAndSettle();

    expect(sent.map((s) => s.$1), [[1], [2]]);
    expect(find.byType(KindSuggestionSheet), findsNothing);
  });

  testWidgets('a sheet swiped away is not opened again for the same cards', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences)];
    await pump(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await suggestions.refresh();
    await tester.pumpAndSettle();

    expect(sent, isEmpty);
    expect(find.byType(KindSuggestionSheet), findsNothing);

    server = [...server, _card(2, 'see you soon', CardKind.sentences)];
    await suggestions.refresh();
    await tester.pumpAndSettle();
    expect(find.text('2 of these look like sentences'), findsOneWidget, reason: 'a new one asks for both');
  });

  testWidgets('a card that arrives while the sheet is open is not answered unseen', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences)];
    await pump(tester);
    server = [...server, _card(2, 'see you soon', CardKind.sentences)];
    await suggestions.refresh();

    await tester.tap(find.text('Move to Phrases'));
    await tester.pumpAndSettle();

    expect(sent.single.$1, [1]);
    expect(find.text('see you soon'), findsOneWidget);
  });

  testWidgets('a failed answer says so, keeps the suggestion and reloads nothing', (tester) async {
    server = [_card(1, 'how are you', CardKind.sentences)];
    offline = true;
    await pump(tester);
    await tester.tap(find.text('Move to Phrases'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Please try again'), findsOneWidget);
    expect(moved, isEmpty);
    expect(userCards.generation, 0);
    expect(suggestions.pending, hasLength(1));
    expect(find.byType(KindSuggestionSheet), findsNothing, reason: 'not at once, offline it would loop');
    await tester.pump(const Duration(seconds: 5)); // the error toast goes
  });
}
