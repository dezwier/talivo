import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/app_home.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_lesson_view.dart';
import 'package:archipelago/src/common_widgets/kind_suggestion_sheet.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/common_widgets/notification_bell.dart';
import 'package:archipelago/src/common_widgets/offline_symbol.dart';

import 'support/cards_screen_harness.dart';
import 'support/exercise_fixtures.dart';
import 'support/fake_connectivity.dart';
import 'support/mock_api.dart';

final _user = User(
  id: 7,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  langLearning: 'it',
  createdAt: '2026-01-01T00:00:00Z',
);

/// Enough cards for the list to scroll.
final _cards = [
  for (var id = 1; id <= 40; id++)
    <String, dynamic>{
      'concept_id': id,
      'lemmas': [
        {'id': id * 10, 'concept_id': id, 'language_code': 'en', 'translation': 'word $id'},
        {'id': id * 10 + 1, 'concept_id': id, 'language_code': 'it', 'translation': 'parola $id'},
      ],
    },
];

void main() {
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    api.dictionaryItems = _cards;
  });

  /// The whole home shell of a signed-in user, open on Learn in Words.
  Future<StudyModeProvider> pumpHome(
    WidgetTester tester, {
    List<KindSuggestion> suggestions = const [],
    FakeConnectivity? connectivity,
  }) async {
    final harness = CardsScreenHarness(
      user: _user,
      decks: const [],
      suggestions: suggestions,
      connectivity: connectivity,
    );
    final studyMode = StudyModeProvider(harness.auth, hasCourse: (_, __) async => false);
    final activity = LanguageActivityProvider(harness.auth);
    final notifications = UserNotificationStore();
    addTearDown(() {
      studyMode.dispose();
      activity.dispose();
      notifications.dispose();
      harness.dispose();
      SingleConceptLessonNotifier().clear();
    });
    await tester.runAsync(() => studyMode.settled);
    harness.splashHold.setInitialPageReady(true); // as the home does before Learn shows
    await harness.pump(
      tester,
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<StudyModeProvider>.value(value: studyMode),
          ChangeNotifierProvider<LanguageActivityProvider>.value(value: activity),
          ChangeNotifierProvider<UserNotificationStore>.value(value: notifications),
        ],
        child: const TalivoAppHome(),
      ),
    );
    await pumpHubFrames(tester);
    return studyMode;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> select(WidgetTester tester, StudyModeProvider studyMode, StudyMode mode) async {
    await studyMode.select(mode);
    await pumpHubFrames(tester);
  }

  Future<void> openTab(WidgetTester tester, int tab) async {
    await tester.tap(find.text(tab == AppHomeTabIndex.cards ? 'Cards' : 'Learn').last);
    await pumpHubFrames(tester);
  }

  // The finders skip offstage widgets: these are the screens on view.
  CardKind shownCards(WidgetTester tester) => tester.widget<CardsScreen>(find.byType(CardsScreen)).kind;
  LearnTabScreen shownLearn(WidgetTester tester) => tester.widget<LearnTabScreen>(find.byType(LearnTabScreen));

  Finder learnOf(CardKind kind) => find.byWidgetPredicate(
        (widget) => widget is LearnTabScreen && widget.kind == kind,
        skipOffstage: false,
      );

  testWidgets('Words and Phrases each have their own Learn and Cards screens', (tester) async {
    final studyMode = await pumpHome(tester);
    expect(shownLearn(tester).kind, CardKind.words);

    await select(tester, studyMode, StudyMode.phrases);
    expect(shownLearn(tester).kind, CardKind.sentences);
    expect(shownLearn(tester).isCurrentTab, isTrue);
    expect(tester.widget<LearnTabScreen>(learnOf(CardKind.words)).isCurrentTab, isFalse);

    await openTab(tester, AppHomeTabIndex.cards);
    expect(shownCards(tester), CardKind.sentences);
    await select(tester, studyMode, StudyMode.vocabulary);
    expect(shownCards(tester), CardKind.words);
    expect(find.byType(CardsScreen, skipOffstage: false), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('Words keeps its scroll position while Phrases shows, and each scrolls to its own top', (tester) async {
    final studyMode = await pumpHome(tester);
    await openTab(tester, AppHomeTabIndex.cards);

    // The card list of the screen on view.
    ScrollPosition list() => tester
        .stateList<ScrollableState>(
            find.descendant(of: find.byType(CardsScreen), matching: find.byType(Scrollable)))
        .map((state) => state.position)
        .firstWhere((position) => position.axis == Axis.vertical);

    list().jumpTo(300);
    await pumpHubFrames(tester);
    final words = list();

    await select(tester, studyMode, StudyMode.phrases);
    expect(list(), isNot(same(words)));
    expect(list().pixels, 0);
    list().jumpTo(200);
    await pumpHubFrames(tester);

    // The tab that is already open, tapped again.
    await openTab(tester, AppHomeTabIndex.cards);
    await tester.pump(const Duration(seconds: 1));
    expect(list().pixels, 0);

    await select(tester, studyMode, StudyMode.vocabulary);
    expect(list(), same(words));
    expect(list().pixels, 300);
    await close(tester);
  });

  testWidgets('a lesson for a sentence card starts on the Phrases Learn screen, not built before', (tester) async {
    api.lessonConcept = conceptFixture(id: 5, learningTerm: 'una frase', nativeTerm: 'a sentence');
    // The lesson asks the device's volume (audio exercises); unanswered, it would wait for ever.
    const volume = MethodChannel('com.kurenai7968.volume_controller.method');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volume, (_) async => 1.0);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volume, null));
    final studyMode = await pumpHome(tester);
    await openTab(tester, AppHomeTabIndex.cards);
    expect(learnOf(CardKind.sentences), findsNothing);

    SingleConceptLessonNotifier().request(
      5,
      kind: CardKind.sentences,
      context: tester.element(find.byType(CardsScreen)),
    );
    await pumpHubFrames(tester);

    expect(studyMode.mode, StudyMode.phrases);
    expect(shownLearn(tester).kind, CardKind.sentences);
    expect(find.byType(LearnLessonView), findsOneWidget);
    // One lesson asked for: the Words hub does not ask too.
    expect(api.singleCardLessons, [5]);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('without a connection the offline symbol takes the bell\'s place', (tester) async {
    final connectivity = FakeConnectivity();
    await pumpHome(tester, connectivity: connectivity);
    expect(find.byType(NotificationBell), findsOneWidget);
    expect(find.byType(OfflineSymbol), findsNothing);

    connectivity.online = false;
    await pumpHubFrames(tester);
    expect(find.byType(NotificationBell), findsNothing);
    expect(find.byType(OfflineSymbol), findsOneWidget);

    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(find.byType(NotificationBell), findsOneWidget);
    await close(tester);
  });

  testWidgets('cards due opens Learn on Words', (tester) async {
    final studyMode = await pumpHome(tester);
    await select(tester, studyMode, StudyMode.phrases);
    await openTab(tester, AppHomeTabIndex.cards);

    tester.widget<NotificationBell>(find.byType(NotificationBell)).onTapItem(HeavyTaskType.cardsDue, null);
    await pumpHubFrames(tester);

    expect(studyMode.mode, StudyMode.vocabulary);
    expect(shownLearn(tester).kind, CardKind.words);
    await close(tester);
  });

  testWidgets('cards due with only phrases due opens Learn on Phrases', (tester) async {
    final studyMode = await pumpHome(tester);
    await openTab(tester, AppHomeTabIndex.cards);

    tester
        .widget<NotificationBell>(find.byType(NotificationBell))
        .onTapItem(HeavyTaskType.cardsDue, {'due_words_count': 0, 'due_sentences_count': 12});
    await pumpHubFrames(tester);

    expect(studyMode.mode, StudyMode.phrases);
    expect(shownLearn(tester).kind, CardKind.sentences);
    await close(tester);
  });

  testWidgets('a question left over from a closed app is asked when the home shows', (tester) async {
    await pumpHome(tester, suggestions: const [
      KindSuggestion(conceptId: 1, term: 'how are you', kind: CardKind.words, suggestedKind: CardKind.sentences),
    ]);

    expect(find.byType(KindSuggestionSheet), findsOneWidget);
    expect(find.text('This looks like a sentence'), findsOneWidget);
    await close(tester);
  });
}
