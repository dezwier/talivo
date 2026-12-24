import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/app_home_bar_title.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/features/shared/data/study_mode_store.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';

import 'support/pump_app.dart';

void main() {
  late AuthProvider auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'it',
        createdAt: '2026-01-01T00:00:00Z',
      ));
  });
  tearDown(() => auth.dispose());

  Future<StudyModeProvider> pumpTitle(WidgetTester tester, {required bool course, required int tab}) async {
    final provider = StudyModeProvider(auth, hasCourse: (_, __) async => course);
    addTearDown(provider.dispose);
    await tester.runAsync(() => provider.settled);
    await pumpLocalizedApp(
      tester,
      Container(color: Colors.black, alignment: Alignment.center, child: AppHomeBarTitle(tabIndex: tab)),
      providers: [ChangeNotifierProvider<StudyModeProvider>.value(value: provider)],
      size: const Size(390, 200),
    );
    await tester.pump();
    return provider;
  }

  final switchFinder = find.byKey(const ValueKey<String>(AppHomeBarTitle.switchKey));

  testWidgets('with a course, every tab shows the Words | Rules switch, no title', (tester) async {
    for (final tab in [AppHomeTabIndex.cards, AppHomeTabIndex.learn, AppHomeTabIndex.profile]) {
      await pumpTitle(tester, course: true, tab: tab);
      expect(switchFinder, findsOneWidget);
      expect(find.text('Words'), findsOneWidget);
      expect(find.text('Rules'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(AppHomeBarTitle.titleKey)), findsNothing);
    }
  });

  testWidgets('without a course the switch is hidden and the screen title shows', (tester) async {
    await pumpTitle(tester, course: false, tab: AppHomeTabIndex.learn);
    expect(switchFinder, findsNothing);
    expect(find.byKey(const ValueKey<String>(AppHomeBarTitle.titleKey)), findsOneWidget);
    expect(find.text('Rules'), findsNothing);
  });

  testWidgets('Profile without a course shows its title, not the switch', (tester) async {
    await pumpTitle(tester, course: false, tab: AppHomeTabIndex.profile);
    expect(switchFinder, findsNothing);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('tapping Rules switches the whole app to Rules', (tester) async {
    final provider = await pumpTitle(tester, course: true, tab: AppHomeTabIndex.cards);
    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    expect(provider.mode, StudyMode.theory);
    final widget = tester.widget<StudyModeSwitch>(find.byType(StudyModeSwitch));
    expect(widget.mode, StudyMode.theory);

    await tester.tap(find.text('Words'));
    await tester.pumpAndSettle();
    expect(provider.mode, StudyMode.vocabulary);
 
    // The tap target is the bar's height, not only the track.
    final rect = tester.getRect(find.byType(StudyModeSwitch));
    expect(rect.height, greaterThanOrEqualTo(StudyModeSwitch.hitHeight));
    await tester.tapAt(Offset(rect.right - 20, rect.top + 2));
    await tester.pumpAndSettle();
    expect(provider.mode, StudyMode.theory);
  });

  testWidgets("while the pair's mode loads: neither the switch nor a title (no flash)", (tester) async {
    final store = _HeldStore();
    final provider = StudyModeProvider(auth, hasCourse: (_, __) async => true, store: store);
    addTearDown(provider.dispose);
    expect(provider.ready, isFalse);
    await pumpLocalizedApp(
      tester,
      Container(color: Colors.black, alignment: Alignment.center, child: const AppHomeBarTitle(tabIndex: AppHomeTabIndex.learn)),
      providers: [ChangeNotifierProvider<StudyModeProvider>.value(value: provider)],
      size: const Size(390, 200),
    );
    expect(switchFinder, findsNothing);
    expect(find.byKey(const ValueKey<String>(AppHomeBarTitle.titleKey)), findsNothing);
    store.held.complete();
    await tester.runAsync(() => provider.settled);
    await tester.pump();
    expect(switchFinder, findsOneWidget);
  });
}

/// Reads nothing until [held] completes.
class _HeldStore extends StudyModeStore {
  final held = Completer<void>();

  @override
  Future<({StudyMode? mode, bool? hasCourse, bool? hasSymbols})> read(int userId, String native, String learning) async {
    await held.future;
    return (mode: null, hasCourse: true, hasSymbols: null);
  }

  @override
  Future<void> saveHasCourse(int userId, String native, String learning, bool hasCourse) async {}
}
