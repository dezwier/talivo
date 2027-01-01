import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/language_change_coordinator.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_board_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_stop_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/course_lesson_view.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations_en.dart';

import '../../support/account_server.dart';
import '../../support/fake_connectivity.dart';
import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

/// The Rules hub after a switch from Italian to Spanish made without a connection, with the board
/// and the cards of Spanish kept on the device.
void main() {
  final server = AccountServer();
  final originalSend = LessonService.send;
  final l10n = AppLocalizationsEn();
  late AuthProvider auth;
  late FakeConnectivity connectivity;
  late FakeCourseService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sessionStore.saveToken('token');
    server
      ..reset()
      ..offline = true;
    connectivity = FakeConnectivity()..online = false;
    LessonService.send = (_) async => throw NetworkException('offline');
    mockAudioPlayerChannels();
    auth = AuthProvider();
    service = FakeCourseService(cards: {21: ruleFirstCard(id: 21)})
      ..boardError = NetworkException('offline')
      ..keptBodies.addAll({12: questionFirstCard(), 13: questionFirstCard(id: 13), 21: ruleFirstCard(id: 21)});
  });
  tearDown(() {
    auth.dispose();
    connectivity.dispose();
    LessonService.send = originalSend;
  });

  /// 12 ([due] or not) and 13 are in the deck, 21 is new.
  void keepBoard({bool due = true}) => service.kept['en-es'] = courseBoard([
        courseStep(12, inDeck: true, bin: 2, due: due),
        courseStep(13, inDeck: true, bin: 2),
        courseStep(21),
      ], learning: 'es');

  /// The hub in Spanish: switched to just now, or ([waits] false) the pair the API has.
  Future<void> pumpHub(WidgetTester tester, {bool waits = true, bool due = true}) async {
    LessonOutboxStore.debugReset(); // in the test's own zone, or the board waits for it forever
    keepBoard(due: due);
    auth.debugSetCurrentUserForTest(User.fromJson(AccountServer.userJson(7, learning: waits ? 'it' : 'es')));
    if (waits) await auth.updateUserLanguages(null, 'es');
    expect(auth.languageChangeWaiting, waits);
    await pumpLocalizedApp(
      tester,
      LanguageChangeCoordinator(child: CourseScreen(service: service)),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
      size: const Size(420, 1600),
    );
    await tester.pumpAndSettle();
    service.boardCalls.clear();
  }

  Finder byKey(String key) => find.byKey(ValueKey<String>(key));
  final lesson = find.byType(CourseLessonView);

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  bool isOn(WidgetTester tester, String key) => tester.widget<InkWell>(byKey(key)).onTap != null;

  /// The API takes the change, without the hub being told of a connection.
  Future<void> sendChange(WidgetTester tester) async {
    server.offline = false;
    service
      ..boardError = null
      ..boards['en-es'] = service.kept['en-es']!;
    unawaited(auth.sendLanguageChange());
    await tester.pumpAndSettle();
    expect(auth.languageChangeWaiting, isFalse);
  }

  testWidgets('while a language change waits, New and Review say "needs a connection" and do not start',
      (tester) async {
    await pumpHub(tester);
    expect(find.descendant(of: byKey(CoursePathStrip.reviewKey), matching: find.textContaining(l10n.needsConnection)),
        findsOneWidget);
    expect(find.descendant(of: byKey(CoursePathStrip.learnCellKey), matching: find.text(l10n.needsConnection)),
        findsOneWidget);
    expect(find.textContaining(l10n.learnHubReviewTitle(1)), findsOneWidget); // the number stays
    // Review last: a tap on the button that is off is one on the strip, which opens the board.
    for (final key in [CoursePathStrip.learnCellKey, CoursePathStrip.reviewKey]) {
      expect(isOn(tester, key), isFalse);
      await tapAndSettle(tester, byKey(key));
      expect(lesson, findsNothing);
    }
    // A start that was on its way.
    for (final kind in [CourseLessonKind.review, CourseLessonKind.learn]) {
      tester.widget<CoursePathStrip>(find.byType(CoursePathStrip)).onStart!(kind);
      await tester.pumpAndSettle();
      expect(lesson, findsNothing);
    }
  });

  testWidgets('with nothing due, New on top is held back too', (tester) async {
    await pumpHub(tester, due: false);
    expect(find.descendant(of: byKey(CoursePathStrip.learnKey), matching: find.textContaining(l10n.needsConnection)),
        findsOneWidget);
    expect(isOn(tester, CoursePathStrip.learnKey), isFalse);
    expect(isOn(tester, CoursePathStrip.reviewCellKey), isFalse);
  });

  testWidgets('the board and its stops open, without a start of New', (tester) async {
    await pumpHub(tester);
    await tapAndSettle(tester, byKey(CoursePathStrip.stripKey));
    final board = tester.widget<CourseBoardView>(find.byType(CourseBoardView));
    expect(board.onContinue, isNull);
    board.onOpenStop(board.controller.currentStop!);
    await tester.pumpAndSettle();
    expect(find.byType(CourseStopSheet), findsOneWidget);
    expect(byKey(CourseStopSheet.learnKey), findsNothing);
  });

  testWidgets('Practice starts from what is kept', (tester) async {
    await pumpHub(tester);
    await tapAndSettle(tester, byKey(CoursePathStrip.practiceCellKey));
    expect(tester.widget<CourseLessonView>(lesson).controller.kind, CourseLessonKind.practice);
  });

  testWidgets('once the change is sent, New and Review are back and the hub loads from the API', (tester) async {
    await pumpHub(tester);
    await sendChange(tester);
    expect(service.boardCalls, ['en-es']);
    expect(find.textContaining(l10n.needsConnection), findsNothing);
    expect(isOn(tester, CoursePathStrip.learnCellKey), isTrue);
    await tapAndSettle(tester, byKey(CoursePathStrip.reviewKey));
    expect(lesson, findsOneWidget);
  });

  testWidgets('sent during a Practice, the board is loaded too', (tester) async {
    await pumpHub(tester);
    await tapAndSettle(tester, byKey(CoursePathStrip.practiceCellKey));
    await sendChange(tester);
    expect(lesson, findsOneWidget);
    expect(service.boardCalls, ['en-es']);
  });

  testWidgets('sent because the connection is back, the board is loaded once', (tester) async {
    await pumpHub(tester);
    server.offline = false;
    service
      ..boardError = null
      ..boards['en-es'] = service.kept['en-es']!;
    connectivity.online = true;
    await tester.pumpAndSettle();
    expect(auth.languageChangeWaiting, isFalse);
    expect(service.boardCalls, ['en-es']);
  });

  testWidgets('refused, the board of the pair the API has is loaded, no other', (tester) async {
    await pumpHub(tester);
    server
      ..offline = false
      ..languagesStatus = 422;
    service
      ..boardError = null
      ..boards['en-it'] = courseBoard([courseStep(21)]);
    unawaited(auth.sendLanguageChange());
    await tester.pumpAndSettle();
    expect(service.boardCalls, ['en-it']);
    expect(isOn(tester, CoursePathStrip.learnKey), isTrue);
  });

  testWidgets('with no change waiting, offline New and Review start from what is kept, as before', (tester) async {
    await pumpHub(tester, waits: false);
    expect(find.textContaining(l10n.needsConnection), findsNothing);
    for (final key in [CoursePathStrip.reviewKey, CoursePathStrip.learnCellKey]) {
      await tapAndSettle(tester, byKey(key));
      expect(lesson, findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Dismiss lesson'));
      expect(lesson, findsNothing);
    }
  });

  testWidgets('a New lesson whose cards are on their way when the switch is made does not open', (tester) async {
    await pumpHub(tester, waits: false);
    service
      ..keptBodies.clear()
      ..heldReview = Completer<void>();
    await tester.tap(byKey(CoursePathStrip.learnCellKey));
    await tester.pump();
    service.kept['en-it'] = courseBoard([courseStep(21)]);
    await auth.updateUserLanguages(null, 'it');
    await tester.pump();
    service.heldReview!.complete();
    await tester.pumpAndSettle();
    expect(auth.languageChangeWaiting, isTrue);
    expect(lesson, findsNothing);
  });
}
