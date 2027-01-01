import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/app_router.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/data/language_change_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';

import '../features/learn/lesson_pack_fakes.dart';
import '../support/account_server.dart';
import '../support/cards_screen_harness.dart';
import '../support/fake_connectivity.dart';

/// The home of the app's own route, signed in, with a switch to Spanish made without a connection.
void main() {
  final server = AccountServer();
  final originalSend = LessonService.send;
  late FakeConnectivity connectivity;
  late CardsScreenHarness harness;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server.reset();
    LessonService.send = (lesson) async => server.requests.add('lesson');
    await sessionStore.saveToken('token');
  });
  tearDown(() => LessonService.send = originalSend);

  Future<void> pumpHome(WidgetTester tester) async {
    LessonOutboxStore.debugReset(); // in the test's own zone: its queue would not run there otherwise
    connectivity = FakeConnectivity()..online = false;
    server.offline = true;
    harness = CardsScreenHarness(
      user: User.fromJson(server.user),
      decks: const [],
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
    });
    await tester.runAsync(() => studyMode.settled);
    harness.splashHold.setInitialPageReady(true);
    await harness.pump(
      tester,
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<StudyModeProvider>.value(value: studyMode),
          ChangeNotifierProvider<LanguageActivityProvider>.value(value: activity),
          ChangeNotifierProvider<UserNotificationStore>.value(value: notifications),
        ],
        child: Router.withConfig(config: createAppRouter()),
      ),
    );
    final switched = harness.auth.updateUserLanguages(null, 'es');
    await pumpHubFrames(tester);
    expect((await switched)['offline'], isTrue);
    expect(harness.auth.languageChangeWaiting, isTrue);
    server.requests.clear();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('back online, the switch is sent once, before the lessons that wait', (tester) async {
    await pumpHome(tester);
    await LessonOutboxStore.put(pendingLesson(userId: 7));

    server.offline = false;
    connectivity.online = true;
    await pumpHubFrames(tester);

    expect(server.requests, ['languages en-es', 'lesson']);
    expect(harness.auth.languageChangeWaiting, isFalse);

    connectivity.online = true; // told again, nothing changed
    await pumpHubFrames(tester);
    expect(server.languageRequests, 1);
    await close(tester);
  });

  testWidgets('the app coming to the front sends it, one try each time', (tester) async {
    await pumpHome(tester);
    server
      ..offline = false
      ..languagesStatus = 503;
    Future<void> comeBack() async {
      for (final state in ['inactive', 'hidden', 'paused', 'hidden', 'inactive', 'resumed']) {
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/lifecycle',
          const StringCodec().encodeMessage('AppLifecycleState.$state'),
          (_) {},
        );
      }
      await pumpHubFrames(tester);
    }

    await comeBack();
    expect(server.languageRequests, 1);
    expect(harness.auth.languageChangeWaiting, isTrue);

    server.languagesStatus = null;
    await comeBack();
    expect(server.languageRequests, 2);
    expect(harness.auth.languageChangeWaiting, isFalse);
    await close(tester);
  });

  testWidgets('showing the Learn tab sends it', (tester) async {
    await pumpHome(tester);
    server
      ..offline = false
      ..languagesStatus = 503;
    connectivity.online = true; // the moment it fails
    await pumpHubFrames(tester);
    server.languagesStatus = null;
    await tester.tap(find.text('Cards').last);
    await pumpHubFrames(tester);
    await tester.tap(find.text('Learn').last);
    await pumpHubFrames(tester);
    expect(server.languageRequests, 2);
    expect(harness.auth.languageChangeWaiting, isFalse);
    await close(tester);
  });

  for (final tab in ['Learn', 'Cards']) {
    testWidgets('pull to refresh on $tab sends it first', (tester) async {
      await pumpHome(tester);
      server.cards = [
        {
          'concept_id': 1,
          'lemmas': [
            {'id': 10, 'concept_id': 1, 'language_code': 'en', 'translation': 'word'},
            {'id': 11, 'concept_id': 1, 'language_code': 'es', 'translation': 'palabra'},
          ],
        },
      ];
      server
        ..offline = false
        ..languagesStatus = 503;
      connectivity.online = true; // the moment it fails
      await pumpHubFrames(tester);
      expect(harness.auth.languageChangeWaiting, isTrue);
      await tester.tap(find.text(tab).last);
      await pumpHubFrames(tester);

      server
        ..languagesStatus = null
        ..paths.clear();
      await tester.fling(find.byType(RefreshIndicator).first, const Offset(0, 400), 1000);
      await pumpHubFrames(tester);
      await pumpHubFrames(tester);

      expect(server.paths.first, endsWith('/auth/update-languages'));
      expect(server.paths.where((path) => path.endsWith('/auth/update-languages')), hasLength(1));
      expect(server.paths.length, greaterThan(1)); // the refresh itself
      expect(harness.auth.languageChangeWaiting, isFalse);
      await close(tester);
    });
  }

  testWidgets('a switch the API refuses is said, and the pair of the API is back', (tester) async {
    await pumpHome(tester);
    server
      ..offline = false
      ..languagesStatus = 422;
    connectivity.online = true;
    await pumpHubFrames(tester);

    expect(harness.auth.currentUser!.langLearning, 'it');
    expect(await LanguageChangeStore.waiting(7), isFalse);
    expect(find.widgetWithText(AppSnackbarToast, 'refused'), findsOneWidget);
    await close(tester);
  });
}
