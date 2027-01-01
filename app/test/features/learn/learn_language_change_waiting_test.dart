import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_lesson_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../../support/account_server.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/fake_connectivity.dart';
import '../../support/mock_api.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'lesson_pack_fakes.dart';

final _deck =
    Topic(id: 1, name: 'A1.1 Vocab', createdByUserId: 7, userTopicOwner: true, wordType: CardKind.words.apiValue);

/// The Learn hub after a switch from Italian to Spanish made without a connection, with lessons and
/// bins of Spanish kept on the device.
void main() {
  final api = MockApi();
  const volumeChannel = MethodChannel('com.kurenai7968.volume_controller.method');
  final originalPost = LearnService.post;
  final originalSend = LessonService.send;
  const reviewKey = ValueKey<String>('learn-hub-review-start');
  const newKey = ValueKey<String>('learn-hub-learn');
  const newMainKey = ValueKey<String>('learn-hub-learn-start');
  const practiceKey = ValueKey<String>('learn-hub-practice');

  /// The modes of the packs asked for, oldest first.
  late List<Object?> asked;

  /// The modes whose packs do not come before theirs completes.
  late Map<String, Completer<void>> holding;

  /// No pack can be fetched.
  late bool packsFail;
  late FakeConnectivity connectivity;
  late CardsScreenHarness harness;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sessionStore.saveToken('token');
    mockAudioPlayerChannels();
    api
      ..reset()
      ..account = AccountServer.userJson(7)
      ..bins = {
        'distribution': [
          {'bin': 1, 'count': 15, 'count_due': 12, 'count_not_due': 3},
        ],
      };
    asked = [];
    holding = {};
    packsFail = false;
    LearnService.post = (path, body) async {
      if (api.offline) throw NetworkException('offline');
      if (path == '/lessons/generate') {
        asked.add(body['card_mode']);
        await holding[body['card_mode']]?.future;
        if (packsFail) throw NetworkException('failed');
        // Other cards than the kept packs have.
        return {
          'concepts': [for (var id = 101; id <= 120; id++) <String, dynamic>{'id': id}],
          'native_language': 'en',
          'due_cards_count': 20,
        };
      }
      return {
        'exercises': [
          for (final concept in body['concepts'] as List<Map<String, dynamic>>)
            <String, dynamic>{'id': 'made-${concept['id']}', 'type': 'discovery', 'concept': concept},
        ],
      };
    };
    LessonService.send = (_) async => throw NetworkException('offline');
  });
  tearDown(() {
    LearnService.post = originalPost;
    LessonService.send = originalSend;
  });

  /// The filters of a hub with [_deck] on and nothing else chosen.
  String scopeOfDeck() {
    final auth = AuthProvider()..debugSetCurrentUserForTest(User.fromJson(AccountServer.userJson(7, learning: 'es')));
    final controller = LearnController(auth, kind: CardKind.words)..batchUpdateFilters(topicIds: {1});
    final scope = controller.debugScope;
    controller.dispose();
    auth.dispose();
    return scope;
  }

  /// The hub without a connection, in Spanish: switched to just now, or ([waits] false) the pair
  /// the API has. Its packs are [age] old: after a day they need a top-up. [due]: cards to review.
  /// With [sentBefore] the API took the switch in an earlier run of the app, which closed before it
  /// loaded anything; the API is reachable then.
  Future<void> pumpHub(
    WidgetTester tester, {
    bool waits = true,
    bool sentBefore = false,
    bool deckKept = true,
    Duration age = const Duration(days: 2),
    int due = 12,
    int? lessonFor,
  }) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the hub waits for it forever
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, (_) async => 1.0);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, null));
    if (deckKept) await ApiResponseCache.instance.set('topics', 7, jsonEncode([_deck.toJson()]));
    await ApiResponseCache.instance.set(
      'leitner_words_en_es',
      7,
      LeitnerDistribution(
        languageCode: 'es',
        distribution: [LeitnerBinData(bin: 1, count: due + 3, countDue: due, countNotDue: 3)],
        newConceptsCount: 30,
      ).toJson(),
    );
    final scope = scopeOfDeck();
    for (final mode in [if (due > 0) 'learned', 'new', 'practice']) {
      await LessonPackStore.write(
        userId: 7,
        kind: CardKind.words,
        native: 'en',
        learning: 'es',
        pack: packOf(mode, due: due, scope: scope, fetchedAt: DateTime.now().subtract(age)),
      );
    }
    api.offline = true;
    connectivity = FakeConnectivity()..online = false;
    harness = CardsScreenHarness(
      user: User.fromJson(AccountServer.userJson(7, learning: waits ? 'it' : 'es')),
      connectivity: connectivity,
    );
    addTearDown(harness.dispose);
    harness.splashHold.setInitialPageReady(true);
    if (waits) await harness.auth.updateUserLanguages(null, 'es');
    expect(harness.auth.languageChangeWaiting, waits);
    if (sentBefore) {
      api.offline = false;
      connectivity.online = true;
      await harness.auth.sendLanguageChange();
      expect(harness.auth.languageChangeWaiting, isFalse);
    }
    await harness.pump(
      tester,
      learn: true,
      isCurrentTab: true,
      home: lessonFor == null
          ? null
          : LearnTabScreen(
              kind: CardKind.words,
              singleConceptLessonRequestId: lessonFor,
              singleConceptLessonRequestKey: 1,
            ),
    );
    await pumpHubFrames(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> start(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await pumpHubFrames(tester);
  }

  Future<void> startBy(WidgetTester tester, String cardMode) async {
    unawaited(
        tester.widget<LessonStartWidget>(find.byType(LessonStartWidget)).onGenerateAndStartLesson!(cardMode));
    await pumpHubFrames(tester);
  }

  /// The API is reachable again and takes the change, without the hub being told of a connection.
  Future<void> sendChange(WidgetTester tester) async {
    api.offline = false;
    unawaited(harness.auth.sendLanguageChange());
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(harness.auth.languageChangeWaiting, isFalse);
  }

  bool isOn(WidgetTester tester, Key key) => tester.widget<InkWell>(find.byKey(key)).onTap != null;
  final lesson = find.byType(LearnLessonView);
  final note = find.text('Needs a connection');

  testWidgets('while a language change waits, New and Review say "needs a connection" and do not start',
      (tester) async {
    await pumpHub(tester);
    expect(note, findsNWidgets(2));
    expect(find.descendant(of: find.byKey(newKey), matching: note), findsOneWidget);
    expect(find.text('Review 12 cards'), findsOneWidget); // the numbers stay
    for (final key in [reviewKey, newKey]) {
      expect(isOn(tester, key), isFalse);
      await start(tester, key);
      expect(lesson, findsNothing);
    }
    for (final mode in ['learned', 'new']) {
      await startBy(tester, mode);
      expect(lesson, findsNothing);
      expect(find.byType(LessonStartWidget), findsOneWidget);
      expect(find.text('Failed to load new cards'), findsNothing);
    }
    await close(tester);
  });

  testWidgets('with nothing due, New on top is held back too', (tester) async {
    await pumpHub(tester, due: 0);
    expect(note, findsNWidgets(2));
    expect(isOn(tester, newMainKey), isFalse);
    expect(isOn(tester, const ValueKey<String>('learn-hub-review')), isFalse);
    await close(tester);
  });

  testWidgets('Practice starts from what is kept', (tester) async {
    await pumpHub(tester);
    await start(tester, practiceKey);
    expect(tester.widget<LearnLessonView>(lesson).controller.cardMode, 'practice');
    await close(tester);
  });

  testWidgets('once the change is sent, New and Review are back and the hub loads from the API', (tester) async {
    await pumpHub(tester);
    expect(asked, isEmpty);
    await sendChange(tester);
    expect(asked, ['learned', 'new', 'practice']);
    expect(note, findsNothing);
    expect(isOn(tester, newKey), isTrue);
    await start(tester, reviewKey);
    expect(lesson, findsOneWidget);

    asked.clear();
    harness.auth.debugSetCurrentUserForTest(harness.auth.currentUser); // told again, nothing changed
    await pumpHubFrames(tester);
    expect(asked, isEmpty);
    await close(tester);
  });

  testWidgets('with no change waiting, offline New and Review start from what is kept, as before', (tester) async {
    await pumpHub(tester, waits: false);
    expect(note, findsNothing);
    for (final (key, mode) in [(reviewKey, 'learned'), (newKey, 'new')]) {
      await start(tester, key);
      final controller = tester.widget<LearnLessonView>(lesson).controller;
      expect(controller.cardMode, mode);
      await controller.dismissLesson();
      await pumpHubFrames(tester);
    }
    await close(tester);
  });

  List<Object?> cardsOf(WidgetTester tester) => [
        for (final exercise in tester.widget<LearnLessonView>(lesson).controller.exercises) exercise.concept['id'],
      ];

  Future<void> release(WidgetTester tester, String cardMode) async {
    holding.remove(cardMode)!.complete();
    await pumpHubFrames(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.widget<LearnLessonView>(lesson).controller.dismissLesson();
    await pumpHubFrames(tester);
  }

  Future<void> pull(WidgetTester tester) async {
    unawaited(tester.widget<RefreshIndicator>(find.byType(RefreshIndicator).first).onRefresh());
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
  }

  void holdPacks() {
    for (final mode in ['learned', 'new', 'practice']) {
      holding[mode] = Completer<void>();
    }
  }

  group('after the send, until the packs of the API are there', () {
    testWidgets('Review and New stay off, each until its own pack is there, also in place of one of an hour ago',
        (tester) async {
      holdPacks();
      await pumpHub(tester, age: const Duration(hours: 1));
      await sendChange(tester);
      expect(asked, ['learned']);
      expect(note, findsNWidgets(2));
      for (final (key, mode) in [(reviewKey, 'learned'), (newKey, 'new')]) {
        expect(isOn(tester, key), isFalse);
        await startBy(tester, mode);
        expect(lesson, findsNothing);
      }
      await start(tester, practiceKey);
      expect(tester.widget<LearnLessonView>(lesson).controller.cardMode, 'practice');
      await leave(tester);

      await release(tester, 'learned');
      expect(isOn(tester, reviewKey), isTrue);
      expect(isOn(tester, newKey), isFalse);
      await start(tester, reviewKey);
      expect(cardsOf(tester), contains(101));
      expect(cardsOf(tester), isNot(contains(1)));
      await leave(tester);

      await release(tester, 'new');
      expect(note, findsNothing);
      await start(tester, newKey);
      expect(cardsOf(tester), contains(101));
      await release(tester, 'practice');
      await close(tester);
    });

    testWidgets('the bins are those of the API at once', (tester) async {
      holdPacks();
      await pumpHub(tester);
      api.bins = {
        'distribution': [
          {'bin': 1, 'count': 10, 'count_due': 7, 'count_not_due': 3},
        ],
      };
      await sendChange(tester);
      expect(find.text('Review 7 cards'), findsOneWidget);
      expect(isOn(tester, reviewKey), isFalse);
      await close(tester);
    });

    testWidgets('also in the next run of the app', (tester) async {
      holdPacks();
      await pumpHub(tester, sentBefore: true, age: const Duration(hours: 1));
      expect(asked, ['learned']);
      expect(note, findsNWidgets(2));
      await release(tester, 'learned');
      await start(tester, reviewKey);
      expect(cardsOf(tester), contains(101));
      await close(tester);
    });
  });

  testWidgets('packs that do not load keep Review and New off; a pull to refresh gets them', (tester) async {
    await pumpHub(tester, age: const Duration(hours: 1));
    packsFail = true;
    await sendChange(tester);
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new']); // the Practice pack is not a day old
    expect(note, findsNWidgets(2));
    expect(isOn(tester, reviewKey), isFalse);
    expect(isOn(tester, newKey), isFalse);

    packsFail = false;
    await pull(tester);
    expect(note, findsNothing);
    await start(tester, newKey);
    expect(cardsOf(tester), contains(101));
    await close(tester);
  });

  Future<void> showTab(WidgetTester tester, bool shown) async {
    await harness.pump(tester, learn: true, isCurrentTab: shown);
    await pumpHubFrames(tester);
  }

  for (final due in [12, 0]) {
    testWidgets('packs that did not load are asked for again when the tab is shown ($due due)', (tester) async {
      await pumpHub(tester, age: const Duration(hours: 1));
      if (due == 0) api.bins = {'distribution': <Object?>[]};
      packsFail = true;
      await sendChange(tester);
      await pumpHubFrames(tester);
      expect(note, findsNWidgets(2));

      packsFail = false;
      await showTab(tester, false);
      asked.clear();
      await showTab(tester, true);
      expect(asked, ['learned', 'new']);
      expect(note, findsNothing);
      await startBy(tester, 'new');
      expect(cardsOf(tester), contains(101));
      await leave(tester);

      asked.clear();
      await showTab(tester, false);
      await showTab(tester, true);
      expect(asked, isNot(contains('new'))); // nothing is held any more
      await close(tester);
    });
  }

  testWidgets('packs that did not load are asked for again when the app is back, also of a hidden tab',
      (tester) async {
    await pumpHub(tester, age: const Duration(hours: 1));
    packsFail = true;
    await sendChange(tester);
    await pumpHubFrames(tester);
    await showTab(tester, false);

    packsFail = false;
    asked.clear();
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new']);
    await close(tester);
  });

  testWidgets('sent during a search, the packs come once the search is cleared', (tester) async {
    await pumpHub(tester, age: const Duration(hours: 1));
    await start(tester, practiceKey);
    final controller = tester.widget<LearnLessonView>(lesson).controller;
    await leave(tester);
    controller.setSearchQuery('casa');
    await sendChange(tester);
    expect(asked, isEmpty);

    controller.setSearchQuery('');
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new']);
    expect(note, findsNothing);
    await close(tester);
  });

  testWidgets('sent before the decks are known, the packs come once they are', (tester) async {
    await pumpHub(tester, deckKept: false);
    connectivity.online = true; // says the phone; nothing gets through
    await tester.pump(const Duration(seconds: 3)); // the deck requests give up
    await pumpHubFrames(tester);
    expect(asked, isEmpty);
    api.decks = [_deck.toJson()];
    await sendChange(tester);
    expect(asked, ['learned', 'new', 'practice']);
    expect(isOn(tester, reviewKey), isTrue);
    await close(tester);
  });

  testWidgets('a switch made online holds nothing', (tester) async {
    await pumpHub(tester, waits: false);
    api.offline = false;
    connectivity.online = true;
    await pumpHubFrames(tester);
    unawaited(harness.auth.updateUserLanguages(null, 'it'));
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    holdPacks();
    unawaited(harness.auth.updateUserLanguages(null, 'es'));
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
    expect(harness.auth.currentUser!.langLearning, 'es');
    expect(note, findsNothing);
    await startBy(tester, 'learned');
    expect(lesson, findsOneWidget);
    await close(tester);
  });

  testWidgets('"learn this card" starts nothing while the change waits, and shows no error', (tester) async {
    await pumpHub(tester, lessonFor: 5);
    expect(lesson, findsNothing);
    expect(asked, isEmpty);
    await close(tester);

    // Also with a connection on which the change did not get through yet.
    final auth = harness.auth;
    final controller = LearnController(auth, kind: CardKind.words);
    addTearDown(controller.dispose);
    api.offline = false;
    expect(await controller.generateSingleConceptLesson(conceptId: 5), isFalse);
    expect(asked, isEmpty);
    expect(controller.errorMessage, isNull);
  });

  testWidgets('a "learn this card" on its way when the switch is made does not open', (tester) async {
    await pumpHub(tester, waits: false);
    final controller = LearnController(harness.auth, kind: CardKind.words);
    addTearDown(controller.dispose);
    final answer = Completer<void>();
    final post = LearnService.post;
    api.offline = false;
    LearnService.post = (path, body) async {
      await answer.future;
      return post(path, body);
    };
    final lesson = controller.generateSingleConceptLesson(conceptId: 5);
    await tester.pump();
    api.offline = true;
    await harness.auth.updateUserLanguages(null, 'it');
    expect(harness.auth.languageChangeWaiting, isTrue);
    api.offline = false;
    answer.complete();
    await pumpHubFrames(tester);
    expect(await lesson, isFalse);
    expect(controller.exercises, isEmpty);
    expect(controller.isRefreshing, isFalse);
    await close(tester);
  });
}
