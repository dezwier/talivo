import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/lesson_pack.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_tour_keys.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_lesson_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/mock_api.dart';
import '../course/course_fakes.dart' show mockAudioPlayerChannels;
import 'lesson_pack_fakes.dart';

/// A language of its own: what is kept in memory of a language's scripts stays between tests.
User _user(String learning) => User(
      id: 7,
      username: 'tester',
      email: 'tester@example.com',
      langNative: 'en',
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

final _deck =
    Topic(id: 1, name: 'A1.1 Vocab', createdByUserId: 7, userTopicOwner: true, wordType: CardKind.words.apiValue);

class _Connectivity extends ConnectivityProvider {
  _Connectivity(this._online);

  bool _online;

  @override
  bool get isOnline => _online;

  set online(bool value) {
    _online = value;
    notifyListeners();
  }
}

/// The Learn hub without a connection, and when it comes back.
void main() {
  final api = MockApi();
  const volumeChannel = MethodChannel('com.kurenai7968.volume_controller.method');
  final originalPost = LearnService.post;
  final originalSend = LessonService.send;
  final newCardKey = LearnHubTourKeys.startLearning(CardKind.words);
  const reviewStartKey = ValueKey<String>('learn-hub-review-start');
  const practiceKey = ValueKey<String>('learn-hub-practice');
  const newStartKey = ValueKey<String>('learn-hub-learn-start');

  /// The bodies of the packs asked for, oldest first.
  late List<Map<String, dynamic>> asked;
  late _Connectivity connectivity;
  late Directory cacheRoot;

  List<Object?> askedModes() => [for (final body in asked) body['card_mode']];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cacheRoot = Directory.systemTemp.createTempSync('learn_hub_offline');
    ApiResponseCache.debugUseDirectory(cacheRoot);
    mockAudioPlayerChannels();
    api.reset();
    asked = [];
    LearnService.post = (path, body) async {
      await api.hanging?.future;
      if (api.offline) throw NetworkException('offline');
      if (path == '/lessons/generate') {
        asked.add(body);
        return {
          'concepts': [for (var id = 1; id <= 20; id++) <String, dynamic>{'id': id}],
          'native_language': 'en',
          'total_concepts_count': 20,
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
    LessonService.send = (_) async {
      if (api.offline) throw NetworkException('offline');
    };
  });

  tearDown(() {
    if (cacheRoot.existsSync()) cacheRoot.deleteSync(recursive: true);
    LearnService.post = originalPost;
    LessonService.send = originalSend;
  });

  /// The filters of a hub with [_deck] on and nothing else chosen.
  String scopeOfDeck(String learning) {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(learning));
    final controller =
        LearnController(auth, kind: CardKind.words, lessonCompletionNotifier: LessonCompletionNotifier());
    controller.batchUpdateFilters(topicIds: {1});
    final scope = controller.debugScope;
    controller.dispose();
    auth.dispose();
    return scope;
  }

  Future<void> keepPack(LessonPack pack, {String learning = 'it'}) =>
      LessonPackStore.write(userId: 7, kind: CardKind.words, native: 'en', learning: learning, pack: pack);

  Future<void> seedLeitner({int due = 0, int newCards = 0, String learning = 'it'}) => ApiResponseCache.instance.set(
        'leitner_words_en_$learning',
        7,
        LeitnerDistribution(
          languageCode: learning,
          distribution: [LeitnerBinData(bin: 1, count: due + 3, countDue: due, countNotDue: 3)],
          newConceptsCount: newCards,
        ).toJson(),
      );

  /// The one script of [learning], on the device for longer than it is used without asking again.
  Future<void> seedOldScripts(String learning) async {
    final name = 'filter_lang_scripts_v3_$learning';
    await ApiResponseCache.instance.set(name, 0, jsonEncode([{'script_code': 'latn'}]));
    final file = File('${cacheRoot.path}/0/$name.json');
    final entry = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    entry['ts'] = DateTime.now().subtract(const Duration(days: 3)).toIso8601String();
    file.writeAsStringSync(jsonEncode(entry));
  }

  /// A cold start of the hub, [packs] and (with [deckKept]) the deck on the device. [online] is what
  /// the phone says; [reachable] (null: the same) whether requests get through.
  Future<CardsScreenHarness> pumpHub(
    WidgetTester tester, {
    required bool online,
    List<LessonPack> Function(String scope)? packs,
    bool deckKept = true,
    List<Topic>? decks,
    String learning = 'it',
    bool? reachable,
  }) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the hub waits for it forever
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, (_) async => 1.0);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, null));
    api.offline = !(reachable ?? online);
    if (deckKept) await ApiResponseCache.instance.set('topics', 7, jsonEncode([_deck.toJson()]));
    for (final pack in packs?.call(scopeOfDeck(learning)) ?? const <LessonPack>[]) {
      await keepPack(pack, learning: learning);
    }
    connectivity = _Connectivity(online);
    final harness = CardsScreenHarness(user: _user(learning), decks: decks, connectivity: connectivity);
    addTearDown(harness.dispose);
    harness.splashHold.setInitialPageReady(true);
    await harness.pump(tester, learn: true, isCurrentTab: true);
    await pumpHubFrames(tester);
    return harness;
  }

  Future<void> goOnline(WidgetTester tester) async {
    api.offline = false;
    connectivity.online = true;
    await pumpHubFrames(tester);
    await pumpHubFrames(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  LearnController lesson(WidgetTester tester) =>
      tester.widget<LearnLessonView>(find.byType(LearnLessonView)).controller;

  Future<void> start(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await pumpHubFrames(tester);
  }

  Finder needsConnectionIn(Key key) =>
      find.descendant(of: find.byKey(key), matching: find.text('Needs a connection'));

  /// Answers every card and taps Done on the report.
  Future<void> doWholeLesson(WidgetTester tester) async {
    final learn = lesson(tester);
    for (final exercise in learn.exercises) {
      learn.completeExerciseTracking(
        exercise.copyWith(type: ExerciseType.swipeExercise, concept: {
          ...exercise.concept,
          'learning_lemma': {'id': 51, 'script_id': 1, 'translation': 'gatto', 'language_code': 'it'},
        }),
        ExerciseOutcome.succeeded,
      );
    }
    tester.widget<LearnLessonView>(find.byType(LearnLessonView)).onFinish();
    await pumpHubFrames(tester);
    tester.widget<LessonReportCardWidget>(find.byType(LessonReportCardWidget)).onDone();
    await pumpHubFrames(tester);
  }

  testWidgets('offline with packs: Review starts, the note shows', (tester) async {
    await pumpHub(tester, online: false, packs: (scope) => [packOf('learned', lessons: 2, scope: scope)]);
    expect(find.text('Offline'), findsOneWidget);
    await start(tester, reviewStartKey);
    expect(lesson(tester).exercises, hasLength(10));
    await close(tester);
  });

  testWidgets('offline, New and Practice start from their packs without any count', (tester) async {
    await pumpHub(tester,
        online: false, packs: (scope) => [packOf('new', scope: scope), packOf('practice', scope: scope)]);
    expect(find.text('Needs a connection'), findsOneWidget); // Review
    await start(tester, newStartKey);
    expect(lesson(tester).cardMode, 'new');
    await lesson(tester).dismissLesson();
    await pumpHubFrames(tester);

    await start(tester, practiceKey);
    expect(lesson(tester).cardMode, 'practice');
    await close(tester);
  });

  testWidgets('offline without a New pack: the card says it needs a connection', (tester) async {
    await seedLeitner(due: 12, newCards: 30);
    await pumpHub(tester, online: false, packs: (scope) => [packOf('learned', scope: scope)]);
    expect(needsConnectionIn(newCardKey), findsOneWidget);
    expect(needsConnectionIn(practiceKey), findsOneWidget);
    expect(tester.widget<InkWell>(find.byKey(practiceKey)).onTap, isNull);
    expect(tester.widget<InkWell>(find.byKey(const ValueKey<String>('learn-hub-learn'))).onTap, isNull);
    expect(tester.widget<InkWell>(find.byKey(reviewStartKey)).onTap, isNotNull);
    await close(tester);
  });

  testWidgets('a pack of other filters is not offered', (tester) async {
    await pumpHub(tester, online: false, packs: (_) => [packOf('new', scope: 'other')]);
    expect(needsConnectionIn(newCardKey), findsOneWidget);
    await close(tester);
  });

  testWidgets('the bins show what was last loaded when the load fails', (tester) async {
    await seedLeitner(due: 12);
    await pumpHub(tester, online: false);
    expect(find.byType(LeitnerDistributionCard), findsOneWidget);
    expect(find.text('Review 12 cards'), findsOneWidget);
    await close(tester);
  });

  testWidgets('what an online run loaded is there after an offline restart', (tester) async {
    api.bins = {
      'distribution': [
        {'bin': 1, 'count': 14, 'count_due': 12, 'count_not_due': 2},
      ],
    };
    await pumpHub(tester, online: true);
    expect(askedModes(), ['learned', 'new', 'practice']);
    await close(tester);

    await pumpHub(tester, online: false, deckKept: false);
    expect(find.text('Review 12 cards'), findsOneWidget);
    expect(find.text('Needs a connection'), findsNothing);
    await start(tester, reviewStartKey);
    expect(find.byType(LearnLessonView), findsOneWidget);
    await close(tester);
  });

  testWidgets('nothing kept: no error, no spinner, and it does not go on asking', (tester) async {
    await pumpHub(tester, online: false);
    await pumpHubFrames(tester);
    expect(find.byType(LessonStartWidget), findsOneWidget);
    expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
    expect(find.byType(OfflinePlaceholderCard), findsNothing);
    expect(needsConnectionIn(newCardKey), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // the retries of the first requests
    api.requests.clear();
    await pumpHubFrames(tester);
    expect(api.requests, isEmpty);

    await goOnline(tester);
    expect(find.byType(LeitnerDistributionCard), findsOneWidget);
    await close(tester);
  });

  testWidgets('online: no note, and nothing needs a connection', (tester) async {
    await pumpHub(tester, online: true);
    expect(find.text('Offline'), findsNothing);
    expect(find.text('Needs a connection'), findsNothing);
    connectivity.online = false;
    await tester.pump();
    expect(find.text('Offline'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a whole lesson offline: its cards are no longer due, answers wait, then are sent once',
      (tester) async {
    await seedLeitner(due: 12);
    await pumpHub(tester,
        online: false, packs: (scope) => [packOf('learned', cardsEach: 12, due: 12, scope: scope)]);
    expect(find.text('Review 12 cards'), findsOneWidget);
    await start(tester, reviewStartKey);
    await doWholeLesson(tester);
    expect(find.textContaining('Review 12'), findsNothing);
    expect(find.byKey(reviewStartKey), findsNothing);
    expect(
      find.descendant(
          of: find.byKey(const ValueKey<String>('learn-hub-review')), matching: find.text('Review')),
      findsOneWidget,
    );
    expect(await LessonOutboxStore.pending(), hasLength(1));
    expect(find.byType(LessonStartWidget), findsOneWidget);
    expect(find.text('Needs a connection'), findsWidgets);

    var sent = 0;
    LessonService.send = (_) async => sent++;
    await goOnline(tester);
    expect(sent, 1);
    expect(await LessonOutboxStore.pending(), isEmpty);
    expect(askedModes(), ['learned', 'new', 'practice']);
    await close(tester);
  });

  testWidgets('the due count after a lesson offline is there after a restart, also after a New lesson',
      (tester) async {
    await seedLeitner(due: 25, newCards: 8);
    await pumpHub(tester, online: false, packs: (scope) => [
          packOf('learned', lessons: 2, due: 25, scope: scope),
          packOf('new', scope: scope),
        ]);
    await start(tester, reviewStartKey);
    await doWholeLesson(tester);
    expect(find.text('Review 15 cards'), findsOneWidget);
    await start(tester, const ValueKey<String>('learn-hub-learn'));
    await doWholeLesson(tester);
    expect(find.text('Review 15 cards'), findsOneWidget);
    await close(tester);

    await pumpHub(tester, online: false);
    expect(find.text('Review 15 cards'), findsOneWidget);
    await close(tester);
  });

  testWidgets('offline a start does not wait for the sync of the lesson before', (tester) async {
    await pumpHub(tester, online: false, packs: (scope) => [packOf('learned', lessons: 2, scope: scope)]);
    await start(tester, reviewStartKey);
    final sending = Completer<void>();
    addTearDown(() => sending.isCompleted ? null : sending.complete());
    LessonService.send = (_) => sending.future;
    await doWholeLesson(tester);
    await start(tester, reviewStartKey);
    expect(find.byType(LearnLessonView), findsOneWidget);
    sending.complete();
    await pumpHubFrames(tester);
    await close(tester);
  });

  group('the phone says online, but nothing gets through', () {
    for (final deckKept in const [true, false]) {
      testWidgets('kept Practice starts, and the hub does not go on asking (decks kept: $deckKept)',
          (tester) async {
        await pumpHub(tester,
            online: true,
            reachable: false,
            deckKept: deckKept,
            packs: (scope) => [packOf('practice', scope: scope)]);
        await tester.pump(const Duration(seconds: 5)); // the retries of the first requests
        await pumpHubFrames(tester);
        expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
        expect(find.text('Offline'), findsNothing);
        expect(find.text('Needs a connection'), findsNothing);

        api.requests.clear();
        for (var frame = 0; frame < 40; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
        }
        expect(api.requests.where((request) => request.url.path.endsWith('/leitner-distribution')), isEmpty);
        expect(api.requests.length, lessThan(5)); // a last retry, not one for each frame

        await start(tester, practiceKey);
        expect(lesson(tester).cardMode, 'practice');
        await close(tester);
      });
    }

    testWidgets('showing the tab again loads the bins', (tester) async {
      final harness = await pumpHub(tester, online: true, reachable: false);
      await tester.pump(const Duration(seconds: 5));
      await harness.pump(tester, learn: true);
      api.offline = false;
      await harness.pump(tester, learn: true, isCurrentTab: true);
      await pumpHubFrames(tester);
      expect(find.byType(LeitnerDistributionCard), findsOneWidget);
      await close(tester);
    });

    testWidgets('a pull takes an error off the kept lessons; done ones are no longer due', (tester) async {
      await seedLeitner(due: 12, newCards: 30);
      await pumpHub(tester, online: true, reachable: false, packs: (scope) => [
            packOf('learned', cardsEach: 12, due: 12, scope: scope),
            packOf('practice', scope: scope),
          ]);
      await tester.pump(const Duration(seconds: 5));
      await start(tester, reviewStartKey);
      await doWholeLesson(tester);
      await tester.pump(const Duration(seconds: 5));
      await pumpHubFrames(tester);
      expect(find.textContaining('Review 12'), findsNothing);

      await start(tester, newStartKey);
      expect(find.text('Failed to load new cards'), findsOneWidget);
      await tester.fling(find.text('Failed to load new cards'), const Offset(0, 400), 1000);
      for (var i = 0; i < 6; i++) {
        await pumpHubFrames(tester); // the pull, and its requests with their retries
      }
      expect(find.text('Failed to load new cards'), findsNothing);
      await start(tester, practiceKey);
      expect(find.byType(LearnLessonView), findsOneWidget);
      await close(tester);
    });
  });

  group('the phone says online, but requests hang', () {
    void hang() {
      final gate = api.hanging = Completer<void>();
      LessonService.send = (_) => gate.future;
    }

    /// The requests answer after all.
    Future<void> release(WidgetTester tester) async {
      api.hanging!.complete();
      api.hanging = null;
      await pumpHubFrames(tester);
      await pumpHubFrames(tester);
    }

    void dueOnline(int due) => api.bins = {
          'distribution': [
            {'bin': 1, 'count': due + 3, 'count_due': due, 'count_not_due': 3},
          ],
        };

    testWidgets('the kept bins show at once, and the fresh ones replace them', (tester) async {
      await seedLeitner(due: 12);
      dueOnline(7);
      hang();
      await pumpHub(tester, online: true);
      expect(find.text('Review 12 cards'), findsOneWidget);
      expect(find.byKey(const ValueKey(LearnHubLoadingPlaceholder.keyName)), findsNothing);
      expect(find.text('Offline'), findsNothing);
      // Which filters are in use is not known yet: nothing to start, so nothing fetched for others.
      expect(tester.widget<InkWell>(find.byKey(reviewStartKey)).onTap, isNull);

      await release(tester);
      expect(find.text('Review 7 cards'), findsOneWidget);
      expect(tester.widget<InkWell>(find.byKey(reviewStartKey)).onTap, isNotNull);
      await close(tester);
    });

    testWidgets('kept Practice starts, also with scripts of days ago', (tester) async {
      await seedLeitner(due: 12, learning: 'bs');
      await seedOldScripts('bs');
      hang();
      await pumpHub(tester,
          online: true, learning: 'bs', packs: (scope) => [packOf('practice', scope: scope)]);
      expect(find.text('Review 12 cards'), findsOneWidget);
      await start(tester, practiceKey);
      expect(lesson(tester).cardMode, 'practice');
      await release(tester);
      await close(tester);
    });

    testWidgets('a second lesson does not wait for the sync of the first, and its end is synced too',
        (tester) async {
      dueOnline(30);
      await pumpHub(tester, online: true);
      await start(tester, reviewStartKey);
      hang();
      await doWholeLesson(tester);
      await start(tester, practiceKey);
      expect(lesson(tester).cardMode, 'practice');
      await doWholeLesson(tester);

      api.requests.clear();
      await release(tester);
      expect(await LessonOutboxStore.pending(), isEmpty);
      expect(
          api.requests.where((request) => request.url.path.endsWith('/leitner-distribution')), hasLength(2));
      await close(tester);
    });
  });

  testWidgets('a load that failed before the connection went does not hide the kept lessons', (tester) async {
    await seedLeitner(due: 12, newCards: 30);
    await pumpHub(tester, online: false, packs: (scope) => [packOf('learned', scope: scope)]);
    connectivity.online = true; // says the phone; no request gets through
    await tester.pump(const Duration(seconds: 3)); // its refresh, with the retries
    await pumpHubFrames(tester);
    unawaited(
        tester.widget<LessonStartWidget>(find.byType(LessonStartWidget)).onGenerateAndStartLesson!('new'));
    await pumpHubFrames(tester);
    expect(find.text('Failed to load new cards'), findsOneWidget);

    connectivity.online = false;
    await pumpHubFrames(tester);
    expect(find.text('Failed to load new cards'), findsNothing);
    expect(find.byType(OfflinePlaceholderCard), findsNothing);
    await start(tester, reviewStartKey);
    expect(find.byType(LearnLessonView), findsOneWidget);
    await close(tester);
  });

  group('the decks are not known', () {
    testWidgets('a kept lesson starts within two seconds; connected, the decks come before the packs',
        (tester) async {
      await pumpHub(tester, online: false, deckKept: false, packs: (scope) => [packOf('learned', scope: scope)]);
      await start(tester, reviewStartKey);
      expect(find.byType(LearnLessonView), findsOneWidget);
      await lesson(tester).dismissLesson();
      await pumpHubFrames(tester);
      await tester.pump(const Duration(seconds: 3)); // the deck request gives up

      api.decks = [_deck.toJson()];
      await goOnline(tester);
      // The Review pack is for these filters and fresh: it stays.
      expect(askedModes(), ['new', 'practice']);
      expect([for (final body in asked) (body['topic_ids'] ?? body['filter_config']).toString()],
          everyElement(contains('1')));
      await close(tester);
    });

    testWidgets('bins kept on the device show', (tester) async {
      await seedLeitner(due: 12);
      await pumpHub(tester, online: false, deckKept: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Review 12 cards'), findsOneWidget);
      await close(tester);
    });
  });

  group('a chosen script stays', () {
    Future<void> chooseScript(String learning) =>
        ConceptFilterSheetPrefsStore.forScope(ConceptFilterSheetPrefsScope.learn, kind: CardKind.words).save(
          userId: 7,
          learningLanguageCode: learning,
          prefs: ConceptFilterSheetPrefs.snapshot(
            selectedTopicIds: {1},
            allAvailableTopicIds: {1},
            includeWithoutTopic: false,
            hasImages: true,
            hasNoImages: true,
            hasAudio: true,
            hasNoAudio: true,
            isComplete: true,
            isIncomplete: true,
            leitnerBins: const {},
            wordTypes: const {},
            learningScriptCodes: {'latn'},
          ),
        );

    for (final (learning, kept) in const [('sr', false), ('az', true)]) {
      testWidgets('after an offline restart (scripts kept: $kept)', (tester) async {
        await chooseScript(learning);
        if (kept) {
          await ApiResponseCache.instance.set(
            'filter_lang_scripts_v3_$learning',
            0,
            jsonEncode([
              {'script_code': 'latn'},
              {'script_code': 'cyrl'},
            ]),
          );
        }
        final harness = await pumpHub(tester, online: false, learning: learning);
        harness.languages.notifyListeners();
        await pumpHubFrames(tester);
        await goOnline(tester);
        expect(asked, isNotEmpty);
        expect([for (final body in asked) '$body'], everyElement(contains('latn')));
        await close(tester);
      });
    }
  });

  group('the filter sheet', () {
    Future<void> openSheet(WidgetTester tester) async {
      tester.widget<LessonStartWidget>(find.byType(LessonStartWidget)).onFilterPressed!();
      await pumpHubFrames(tester);
      expect(find.byType(FilterSheet), findsOneWidget);
    }

    testWidgets('offline its filters are off and closing it applies nothing', (tester) async {
      await pumpHub(tester, online: false, packs: (scope) => [packOf('new', scope: scope)]);
      await openSheet(tester);
      final sheet = find.byType(FilterSheet);
      expect(find.descendant(of: sheet, matching: find.text('Needs a connection')), findsOneWidget);
      await tester.tap(find.descendant(of: sheet, matching: find.textContaining('A1')).first, warnIfMissed: false);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await pumpHubFrames(tester);
      expect(find.byType(FilterSheet), findsNothing);
      expect(tester.widget<InkWell>(find.byKey(newStartKey)).onTap, isNotNull);
      await close(tester);
    });

    testWidgets('online it says nothing of it', (tester) async {
      await pumpHub(tester, online: true);
      await openSheet(tester);
      expect(find.text('Needs a connection'), findsNothing);
      await close(tester);
    });
  });

  testWidgets('connected again during a lesson: the packs only, the hub waits for its end', (tester) async {
    await seedLeitner(due: 12);
    await pumpHub(tester, online: false, packs: (scope) => [packOf('learned', lessons: 2, scope: scope)]);
    await start(tester, reviewStartKey);
    await tester.pump(const Duration(seconds: 3));
    api.requests.clear();
    await goOnline(tester);
    expect(find.byType(LearnLessonView), findsOneWidget);
    expect(askedModes(), ['new', 'practice']);
    expect(api.requests.where((request) => request.url.path.endsWith('/leitner-distribution')), isEmpty);
    await close(tester);
  });
}
