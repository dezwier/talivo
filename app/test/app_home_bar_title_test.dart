import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/app_home_bar_title.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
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

  testWidgets('with a course, Cards and Learn show the Vocabulary | Theory switch, no title', (tester) async {
    for (final tab in [AppHomeTabIndex.cards, AppHomeTabIndex.learn]) {
      await pumpTitle(tester, course: true, tab: tab);
      expect(switchFinder, findsOneWidget);
      expect(find.text('Vocabulary'), findsOneWidget);
      expect(find.text('Theory'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>(AppHomeBarTitle.titleKey)), findsNothing);
    }
  });

  testWidgets('without a course the switch is hidden and the screen title shows', (tester) async {
    await pumpTitle(tester, course: false, tab: AppHomeTabIndex.learn);
    expect(switchFinder, findsNothing);
    expect(find.byKey(const ValueKey<String>(AppHomeBarTitle.titleKey)), findsOneWidget);
    expect(find.text('Theory'), findsNothing);
  });

  testWidgets('Profile always shows its title, never the switch', (tester) async {
    await pumpTitle(tester, course: true, tab: AppHomeTabIndex.profile);
    expect(switchFinder, findsNothing);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('tapping Theory switches the whole app to Theory', (tester) async {
    final provider = await pumpTitle(tester, course: true, tab: AppHomeTabIndex.cards);
    await tester.tap(find.text('Theory'));
    await tester.pumpAndSettle();
    expect(provider.mode, StudyMode.theory);
    final widget = tester.widget<StudyModeSwitch>(find.byType(StudyModeSwitch));
    expect(widget.mode, StudyMode.theory);

    await tester.tap(find.text('Vocabulary'));
    await tester.pumpAndSettle();
    expect(provider.mode, StudyMode.vocabulary);
  });
}
