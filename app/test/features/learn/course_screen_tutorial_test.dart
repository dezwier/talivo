import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('Tips walks through every course hub card', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;

    final auth = AuthProvider();
    final connectivity = ConnectivityProvider();
    final cefrProgress = CefrProgressProvider(auth);
    addTearDown(auth.dispose);
    addTearDown(connectivity.dispose);
    addTearDown(cefrProgress.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<ConnectivityProvider>.value(
            value: connectivity,
          ),
          ChangeNotifierProvider<CefrProgressProvider>.value(
            value: cefrProgress,
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: CourseScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.byType(TipsBadgeButton));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.courseTutorialIntro), findsOneWidget);

    Future<void> nextExpects(String message) async {
      await tester.tap(find.text(l10n.commonTutorialNext));
      await tester.pump();
      await tester.pump();
      expect(find.text(message), findsOneWidget);
    }

    await nextExpects(l10n.courseTutorialNextStep);
    await nextExpects(l10n.courseTutorialPractice);
    await nextExpects(l10n.courseTutorialCatalog);
    await nextExpects(l10n.courseTutorialFavorites);
    await nextExpects(l10n.courseTutorialPath);
  });
}
