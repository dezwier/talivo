import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import '../../support/create_harness.dart' show createTestUser;
import '../../support/mock_api.dart';
import '../../support/pump_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();

  const has = {
    'jp': {StudyMode.symbols},
    'es': {StudyMode.theory},
    'fr': <StudyMode>{},
  };
  const names = {'jp': 'Japanese', 'es': 'Spanish', 'fr': 'French'};

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    api.languages = [
      for (final entry in names.entries) {'code': entry.key, 'name': entry.value},
    ];
  });

  Future<void> pumpRankings(WidgetTester tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(createTestUser);
    final languages = LanguagesProvider();
    final studyMode = StudyModeProvider(auth, hasCourse: (native, learning) async => false);
    final topics = TopicsProvider(auth, fetchTopics: ({int? userId}) async => []);
    final connectivity = ConnectivityProvider();
    addTearDown(() {
      topics.dispose();
      connectivity.dispose();
      studyMode.dispose();
      languages.dispose();
      auth.dispose();
    });
    await pumpLocalizedApp(
      tester,
      CommunityDrawerTab(subjectsOf: (_, learning) async => has[learning]!),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
        ChangeNotifierProvider<StudyModeProvider>.value(value: studyMode),
        ChangeNotifierProvider<TopicsProvider>.value(value: topics),
        ChangeNotifierProvider<ConnectivityProvider>.value(value: connectivity),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> pickLanguage(WidgetTester tester, String name) async {
    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  /// The subjects the switch offers, left to right.
  List<StudyMode> offered(WidgetTester tester) {
    final switchWidget = tester.widget<StudyModeSwitch>(find.byType(StudyModeSwitch));
    return switchWidget.modes;
  }

  String? lastSubjectAsked() => api.requests
      .lastWhere((request) => request.url.path.contains('/users/leaderboard/'))
      .url
      .queryParameters['subject'];

  testWidgets('a language ranks Words and Phrases, with Symbols and Rules when it has them', (tester) async {
    await pumpRankings(tester);
    expect(offered(tester), StudyMode.values);

    await pickLanguage(tester, 'Japanese');
    expect(offered(tester), [StudyMode.symbols, StudyMode.vocabulary, StudyMode.phrases]);
    await pickLanguage(tester, 'Spanish (Spain)');
    expect(offered(tester), [StudyMode.vocabulary, StudyMode.phrases, StudyMode.theory]);
    await pickLanguage(tester, 'French');
    expect(offered(tester), [StudyMode.vocabulary, StudyMode.phrases]);
  });

  testWidgets('Phrases stays picked when one language is chosen', (tester) async {
    await pumpRankings(tester);
    await tester.tap(find.byKey(ValueKey<String>(StudyModeSwitch.segmentKey(StudyMode.phrases))));
    await tester.pumpAndSettle();
    expect(lastSubjectAsked(), 'phrases');

    await pickLanguage(tester, 'French');
    expect(tester.widget<StudyModeSwitch>(find.byType(StudyModeSwitch)).mode, StudyMode.phrases);
    expect(lastSubjectAsked(), 'phrases');
  });
}
