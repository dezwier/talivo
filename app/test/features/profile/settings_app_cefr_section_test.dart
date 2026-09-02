import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/talks_cefr_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_cefr_section.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

User _user() {
  return User(
    id: 9,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    langLearning: 'lt',
    createdAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('settings App tab shows CEFR buttons and can override Course',
      (tester) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user());
    final cefr = TalksCefrController(
      loadCourseCefr: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          'A2',
    );
    addTearDown(auth.dispose);
    addTearDown(cefr.dispose);

    await cefr.bind(
      userId: 9,
      learningLanguageCode: 'lt',
      nativeLanguageCode: 'en',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<TalksCefrController>.value(value: cefr),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: SettingsAppCefrSection(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    auth.debugSetCurrentUserForTest(_user());
    await tester.pumpAndSettle();

    expect(cefr.effectiveCefr, 'A2');
    expect(find.text('Language level'), findsOneWidget);
    expect(find.byType(ChatCefrSelector), findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('C2'), findsOneWidget);

    await tester.tap(find.text('B1'));
    await tester.pumpAndSettle();
    expect(cefr.effectiveCefr, 'B1');
    expect(cefr.overrideCefr, 'B1');
  });
}
