import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_lesson_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';

import '../../support/cards_screen_harness.dart';
import '../../support/mock_api.dart';

final _user = User(
  id: 7,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  langLearning: 'it',
  createdAt: '2026-01-01T00:00:00Z',
);

final _decks = [
  Topic(id: 1, name: 'A1.1 Vocab', createdByUserId: 7, userTopicOwner: true, wordType: CardKind.words.apiValue),
];

class _Connectivity extends ConnectivityProvider {
  bool _online = true;

  @override
  bool get isOnline => _online;

  set online(bool value) {
    _online = value;
    notifyListeners();
  }
}

/// When the Learn hub asks for its packs, and for which.
void main() {
  final api = MockApi();
  const volumeChannel = MethodChannel('com.kurenai7968.volume_controller.method');
  final originalPost = LearnService.post;
  final originalSend = LessonService.send;

  /// The mode of each pack asked for, oldest first.
  late List<String> asked;

  /// How many cards each pack gets.
  late int cards;

  /// The modes the API has no cards for.
  late Set<String> emptyModes;
  late _Connectivity connectivity;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    asked = [];
    cards = 20;
    emptyModes = {};
    LearnService.post = (path, body) async {
      if (path == '/lessons/generate') {
        final mode = body['card_mode'] as String;
        asked.add(mode);
        return {
          'concepts': [for (var id = 1; id <= (emptyModes.contains(mode) ? 0 : cards); id++) <String, dynamic>{'id': id}],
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
    LessonService.send = (_) async {};
  });

  tearDown(() {
    LearnService.post = originalPost;
    LessonService.send = originalSend;
  });

  /// The hub after its cold start, its three packs fetched.
  Future<CardsScreenHarness> open(WidgetTester tester) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the hub waits for it forever
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, (_) async => 1.0);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(volumeChannel, null));
    connectivity = _Connectivity();
    final harness = CardsScreenHarness(user: _user, decks: _decks, connectivity: connectivity);
    addTearDown(harness.dispose);
    harness.splashHold.setInitialPageReady(true);
    await harness.pump(tester, learn: true, isCurrentTab: true);
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new', 'practice']);
    asked.clear();
    return harness;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  void backInTheApp(WidgetTester tester) {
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
  }

  testWidgets('back in the app: fresh packs are left alone; a pull fetches all three', (tester) async {
    await open(tester);
    backInTheApp(tester);
    await pumpHubFrames(tester);
    expect(asked, isEmpty);

    await tester.fling(find.byType(LessonStartWidget), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new', 'practice']);
    await close(tester);
  });

  testWidgets('cards changed: no pack is fetched until the next moment, then all three', (tester) async {
    final harness = await open(tester);
    harness.userCardsRefresh.request(userId: 7);
    await pumpHubFrames(tester);
    expect(asked, isEmpty);

    backInTheApp(tester);
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new', 'practice']);
    await close(tester);
  });

  testWidgets('cards changed while another tab shows: the hub asks the API for nothing', (tester) async {
    final harness = await open(tester);
    await harness.pump(tester, learn: true); // no longer the current tab
    api.requests.clear();
    harness.userCardsRefresh.request(userId: 7);
    await pumpHubFrames(tester);
    expect(asked, isEmpty);
    expect(api.requests, isEmpty);
    await close(tester);
  });

  testWidgets('connected again: the waiting lesson goes first, then what needs it is fetched', (tester) async {
    final harness = await open(tester);
    LessonService.send = (_) async => throw NetworkException('offline');
    connectivity.online = false;
    await LessonOutboxStore.put(PendingLesson(
      id: 'waiting',
      userId: 7,
      kind: 'new',
      exercises: const [
        {'lemma_id': 51, 'script_id': 1, 'exercise_type': 'swipe', 'result': 'success'},
      ],
      savedAt: DateTime.now(),
    ));
    harness.userCardsRefresh.request(userId: 7); // the packs are out of date
    await pumpHubFrames(tester);
    expect(asked, isEmpty);

    LessonService.send = (_) async => asked.add('sent');
    connectivity.online = true;
    await pumpHubFrames(tester);
    expect(asked, ['sent', 'learned', 'new', 'practice']);
    await close(tester);
  });

  for (final emptyPack in const [false, true]) {
    testWidgets('cards fell due while the hub is open: new counts, a Review pack only without one '
        '(empty: $emptyPack)', (tester) async {
      cards = emptyPack ? 0 : 20;
      api.bins = {
        'distribution': [
          {'bin': 1, 'count': 30, 'count_due': 0, 'count_not_due': 30},
        ],
        'first_next_review_at': DateTime.now().add(const Duration(seconds: 20)).toUtc().toIso8601String(),
      };
      await open(tester);
      api.bins = {
        'distribution': [
          {'bin': 1, 'count': 30, 'count_due': 21, 'count_not_due': 9},
        ],
      };
      await tester.pump(const Duration(seconds: 22));
      await pumpHubFrames(tester);
      expect(find.text('Review 21 cards'), findsOneWidget);
      expect(asked, [if (emptyPack) 'learned']);
      await close(tester);
    });
  }

  testWidgets("a lesson's end fills a pack of any mode that needs it", (tester) async {
    final harness = await open(tester);
    final hub = tester.widget<LessonStartWidget>(find.byType(LessonStartWidget));
    final starting = hub.onGenerateAndStartLesson!('learned');
    await pumpHubFrames(tester);
    await starting;
    tester.widget<LearnLessonView>(find.byType(LearnLessonView)).onFinish();
    await pumpHubFrames(tester);

    harness.userCardsRefresh.request(userId: 7);
    await pumpHubFrames(tester);
    expect(asked, isEmpty);

    tester.widget<LessonReportCardWidget>(find.byType(LessonReportCardWidget)).onDone();
    await pumpHubFrames(tester);
    expect(asked, ['learned', 'new', 'practice']);
    await close(tester);
  });

  testWidgets('a lesson done online asks for no pack before Done, and then once for each empty one', (tester) async {
    emptyModes = {'new', 'practice'};
    final sent = <PendingLesson>[];
    LessonService.send = (lesson) async => sent.add(lesson);
    await open(tester);
    final hub = tester.widget<LessonStartWidget>(find.byType(LessonStartWidget));
    final starting = hub.onGenerateAndStartLesson!('learned');
    await pumpHubFrames(tester);
    await starting;
    final lesson = tester.widget<LearnLessonView>(find.byType(LearnLessonView));
    final shown = lesson.controller.exercises.first;
    lesson.controller.completeExerciseTracking(
      shown.copyWith(type: ExerciseType.swipeExercise, concept: {
        ...shown.concept,
        'learning_lemma': {'id': 51, 'script_id': 1, 'translation': 'gatto', 'language_code': 'it'},
      }),
      ExerciseOutcome.succeeded,
    );
    lesson.onFinish();
    await pumpHubFrames(tester);
    expect(sent, hasLength(1));
    expect(asked, isEmpty);

    tester.widget<LessonReportCardWidget>(find.byType(LessonReportCardWidget)).onDone();
    await pumpHubFrames(tester);
    expect(asked, ['new', 'practice']);
    await close(tester);
  });

  testWidgets('a tapped "cards due" notification: new counts, and no pack is out of date', (tester) async {
    Map<String, dynamic> due(int count) => {
          'distribution': [
            {'bin': 1, 'count': 30, 'count_due': count, 'count_not_due': 30 - count},
          ],
        };
    api.bins = due(20);
    final harness = await open(tester);
    api.bins = due(21);
    harness.learnKey.currentState!.refreshDueCounts();
    await pumpHubFrames(tester);
    expect(find.text('Review 21 cards'), findsOneWidget);

    // On another tab the hub does it once it shows.
    await harness.pump(tester, learn: true);
    api.requests.clear();
    harness.learnKey.currentState!.refreshDueCounts();
    await pumpHubFrames(tester);
    expect(api.requests, isEmpty);
    api.bins = due(22);
    await harness.pump(tester, learn: true, isCurrentTab: true);
    await pumpHubFrames(tester);
    expect(find.text('Review 22 cards'), findsOneWidget);

    backInTheApp(tester);
    await pumpHubFrames(tester);
    expect(asked, isEmpty);
    await close(tester);
  });
}
