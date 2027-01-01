import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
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
  late _Connectivity connectivity;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    asked = [];
    LearnService.post = (path, body) async {
      if (path == '/lessons/generate') {
        asked.add(body['card_mode'] as String);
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

  testWidgets('cards fell due while the hub is open: the Review pack is fetched, also a fresh one', (tester) async {
    api.bins = {
      'distribution': [
        {'bin': 1, 'count': 3, 'count_due': 1, 'count_not_due': 2},
      ],
      'first_next_review_at': DateTime.now().add(const Duration(seconds: 20)).toUtc().toIso8601String(),
    };
    await open(tester);
    api.bins = {...api.bins}..remove('first_next_review_at');
    await tester.pump(const Duration(seconds: 22));
    await pumpHubFrames(tester);
    expect(asked, ['learned']);
    await close(tester);
  });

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

  testWidgets('cards fell due during a Review lesson: its end fetches the Review pack', (tester) async {
    api.bins = {
      'distribution': [
        {'bin': 1, 'count': 3, 'count_due': 1, 'count_not_due': 2},
      ],
      'first_next_review_at': DateTime.now().add(const Duration(seconds: 20)).toUtc().toIso8601String(),
    };
    await open(tester);
    api.bins = {...api.bins}..remove('first_next_review_at');
    final starting =
        tester.widget<LessonStartWidget>(find.byType(LessonStartWidget)).onGenerateAndStartLesson!('learned');
    await pumpHubFrames(tester);
    await starting;
    await tester.pump(const Duration(seconds: 22));
    await pumpHubFrames(tester);
    expect(asked, isEmpty);

    tester.widget<LearnLessonView>(find.byType(LearnLessonView)).onFinish();
    await pumpHubFrames(tester);
    tester.widget<LessonReportCardWidget>(find.byType(LessonReportCardWidget)).onDone();
    await pumpHubFrames(tester);
    expect(asked, ['learned']);
    await close(tester);
  });

  testWidgets('a tapped "cards due" notification: the Review pack is fetched, New and Practice stay', (tester) async {
    api.bins = {
      'distribution': [
        {'bin': 1, 'count': 3, 'count_due': 1, 'count_not_due': 2},
      ],
    };
    final harness = await open(tester);
    harness.userCardsRefresh.requestDue();
    await pumpHubFrames(tester);
    expect(asked, ['learned']);

    // On another tab the hub does it once it shows.
    asked.clear();
    await harness.pump(tester, learn: true);
    harness.userCardsRefresh.requestDue();
    await pumpHubFrames(tester);
    expect(asked, isEmpty);
    await harness.pump(tester, learn: true, isCurrentTab: true);
    await pumpHubFrames(tester);
    expect(asked, ['learned']);

    backInTheApp(tester);
    await pumpHubFrames(tester);
    expect(asked, ['learned']);
    await close(tester);
  });
}
