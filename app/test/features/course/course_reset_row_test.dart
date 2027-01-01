import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_reset_row.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/domain/pending_lesson.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_connectivity.dart';
import 'course_fakes.dart';

PendingLesson _lesson(String id, {List<int> cards = const [], bool words = false, int userId = 7}) => PendingLesson(
      id: id,
      userId: userId,
      kind: 'practice',
      exercises: words
          ? [
              {'a': 1}
            ]
          : const [],
      theoryExercises: [
        for (final card in cards) {'theory_card_id': card},
      ],
      nativeLanguage: 'en',
      savedAt: DateTime.now(),
    );

/// The outbox reads shared preferences (real async): let it run between frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeCourseService service;
  late CourseResetSignal signal;
  late FakeConnectivity connectivity;
  var fired = 0;
  List<String>? forgottenWhenFired;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonOutboxStore.debugReset();
    service = FakeCourseService(boards: {
      FakeCourseService.pair('en', 'it'): courseBoard([courseStep(1), courseStep(2)]),
    });
    signal = CourseResetSignal.forTest();
    connectivity = FakeConnectivity();
    addTearDown(connectivity.dispose);
    fired = 0;
    forgottenWhenFired = null;
    signal.addListener(() {
      fired++;
      forgottenWhenFired = [...service.forgetCalls];
    });
  });

  Future<void> pumpRow(WidgetTester tester, {String? learning = 'it'}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ConnectivityProvider>.value(
      value: connectivity,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CourseResetRow(
            userId: 7,
            nativeLanguageCode: 'en',
            learningLanguageCode: learning,
            service: service,
            signal: signal,
          ),
        ),
      ),
    ));
  }

  testWidgets('the dialog names what goes; confirming resets the pair and refreshes the board', (tester) async {
    await tester.runAsync(() => LessonOutboxStore.put(_lesson('a', cards: [1, 2])));
    await tester.runAsync(() => LessonOutboxStore.put(_lesson('b', cards: [2, 99], words: true)));
    await tester.runAsync(() => LessonOutboxStore.put(_lesson('c', cards: [1], userId: 8)));
    await pumpRow(tester);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Reset your Course?'), findsOneWidget);
    expect(find.textContaining('cards you learned'), findsOneWidget);
    expect(find.textContaining("can't be undone"), findsOneWidget);
    expect(service.resetCalls, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await _settle(tester);

    expect(service.resetCalls, ['en-it']);
    expect(fired, 1);
    expect(forgottenWhenFired, ['7 en-it'], reason: 'the kept board and cards go before the board loads again');
    expect(find.text('Course reset. The path starts over.'), findsOneWidget);
    final pending = {for (final l in (await tester.runAsync(LessonOutboxStore.pending))!) l.id: l};
    expect(pending.keys, unorderedEquals(['b', 'c'])); // 'a' held nothing else
    expect(pending['b']!.theoryExercises.map((a) => a['theory_card_id']), [99]);
    expect(pending['c']!.theoryExercises, hasLength(1)); // another user's
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('cancel does nothing', (tester) async {
    await tester.runAsync(() => LessonOutboxStore.put(_lesson('a', cards: [1])));
    await pumpRow(tester);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.resetCalls, isEmpty);
    expect(fired, 0);
    expect(await tester.runAsync(LessonOutboxStore.pending), hasLength(1));
  });

  testWidgets('a failed reset says so and keeps everything', (tester) async {
    service.resetError = Exception('offline');
    await tester.runAsync(() => LessonOutboxStore.put(_lesson('a', cards: [1])));
    await pumpRow(tester);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await _settle(tester);
    expect(find.text("Couldn't reset the course. Try again."), findsOneWidget);
    expect(service.forgetCalls, isEmpty);
    expect(fired, 0);
    expect(await tester.runAsync(LessonOutboxStore.pending), hasLength(1));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a new course: the row starts it, then is Reset course again', (tester) async {
    service.newCourse = 2;
    await pumpRow(tester);
    await tester.pumpAndSettle();
    expect(find.text('New course available'), findsOneWidget);
    expect(find.text('Reset course'), findsNothing);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('resets your Theory progress; your vocabulary stays'), findsOneWidget);
    expect(service.resetCalls, isEmpty);
    await tester.tap(find.text('Start new course'));
    await _settle(tester);

    expect(service.resetCalls, ['en-it new']);
    expect(fired, 1);
    expect(find.text('New course started.'), findsOneWidget);
    expect(find.text('Reset course'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('no learning language: no row', (tester) async {
    await pumpRow(tester, learning: null);
    expect(find.text('Reset course'), findsNothing);
  });

  testWidgets('offline the row is off and says it needs a connection; back online it works', (tester) async {
    for (final (newCourse, action) in [(null, 'Reset'), (2, 'Start')]) {
      service.newCourse = newCourse;
      connectivity.online = true;
      await tester.pumpWidget(const SizedBox());
      await pumpRow(tester);
      await tester.pumpAndSettle();
      final button = find.ancestor(of: find.text(action), matching: find.bySubtype<ButtonStyleButton>());
      bool enabled() => tester.widget<ButtonStyleButton>(button).onPressed != null;
      expect(enabled(), isTrue);
      expect(find.text('Needs a connection'), findsNothing);

      connectivity.online = false;
      await tester.pump();
      expect(enabled(), isFalse);
      expect(find.text('Needs a connection'), findsOneWidget);

      connectivity.online = true;
      await tester.pump();
      expect(enabled(), isTrue);
    }
  });
}
