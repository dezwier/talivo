import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/missing_lemma_notice.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/pump_app.dart';

void main() {
  late AuthProvider auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MissingLemmaNotice.languagesChanged();
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 1, username: 'tester', email: 'tester@example.com', langNative: 'nl',
        langLearning: 'ee', createdAt: '2026-01-01T00:00:00Z',
      ));
  });
  tearDown(() => auth.dispose());

  Widget card({
    int conceptId = 1,
    int topicId = 1,
    bool isBeingMade = false,
    bool isFromCache = false,
    bool hasLemma = false,
  }) {
    final item = PairedDictionaryItem(
      conceptId: conceptId,
      topics: [
        {'id': topicId, 'name': 'Topic $topicId'},
      ],
      cards: [
        DictionaryCard(
          id: 1, conceptId: conceptId, languageCode: 'nl', translation: 'huis', entryKind: 'word',
        ),
        if (hasLemma)
          DictionaryCard(
            id: 2, conceptId: conceptId, languageCode: 'ee', translation: 'maja', entryKind: 'word',
          ),
      ],
    );
    return DictionaryItemWidget(
      key: ValueKey<int>(conceptId),
      item: item,
      sourceLanguageCode: 'nl',
      targetLanguageCode: 'ee',
      languageVisibility: const {'nl': true, 'ee': true},
      languagesToShow: const ['nl', 'ee'],
      allItems: [item],
      onEditPressed: () {},
      onLearnPressed: () {},
      onReportPressed: () {},
      useHubScrollableFaces: true,
      isLemmaGenerationInProgress: isBeingMade,
      isFromCache: isFromCache,
    );
  }

  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(localizedApp(
      child,
      scrollable: true,
      width: 400,
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ...conceptCardProviders(),
      ],
    ));
    // The app's texts load first; the card is there from the next frame.
    await tester.pump();
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump();
  }

  Future<void> toastGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
  }

  final toast = find.textContaining('overnight');

  testWidgets('a missing lemma on screen shows the toast, no Generate button', (tester) async {
    await show(tester, card());
    expect(find.text('Translation pending').hitTestable(), findsOneWidget);
    expect(find.text('Generate'), findsNothing);
    expect(toast, findsOneWidget);
    await toastGone(tester);
  });

  testWidgets('no toast with the lemma there, or a new card still being made', (tester) async {
    await show(tester, card(hasLemma: true));
    expect(toast, findsNothing);
    await show(tester, card(isBeingMade: true));
    expect(toast, findsNothing);
  });

  testWidgets('a cached page waits for the server', (tester) async {
    await show(tester, card(isFromCache: true));
    expect(toast, findsNothing);
    await show(tester, card());
    expect(toast, findsOneWidget);
    await toastGone(tester);
  });

  testWidgets('below the fold it waits until scrolled to', (tester) async {
    await show(
      tester,
      Column(children: [const SizedBox(height: 2000), card()]),
    );
    expect(toast, findsNothing);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -1900));
    await tester.pumpAndSettle();
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump();
    expect(toast, findsOneWidget);
    await toastGone(tester);
  });

  testWidgets('under a dialog it waits until that closes', (tester) async {
    await show(tester, const SizedBox());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    showDialog<void>(context: navigator.context, builder: (_) => const Dialog(child: Text('Pick')));
    await tester.pump(const Duration(milliseconds: 300));
    await show(tester, card());
    expect(toast, findsNothing);
    navigator.pop();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump(MissingLemmaNotice.checkInterval);
    await tester.pump();
    expect(toast, findsOneWidget);
    await toastGone(tester);
  });

  testWidgets('once per topic, again for a new topic and after a language change', (tester) async {
    await show(tester, card());
    expect(toast, findsOneWidget);
    await toastGone(tester);

    await show(tester, card(conceptId: 2));
    expect(toast, findsNothing, reason: 'another card of the same topic');

    await show(tester, card(conceptId: 3, topicId: 2));
    expect(toast, findsOneWidget, reason: 'a new topic');
    await toastGone(tester);

    MissingLemmaNotice.languagesChanged();
    await show(tester, card(conceptId: 4));
    expect(toast, findsOneWidget, reason: 'the languages changed');
    await toastGone(tester);
  });
}
