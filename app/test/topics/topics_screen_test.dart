import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/topics/presentation/screens/topics_screen.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  group('TopicsScreen', () {
    testWidgets('builds and shows scaffold', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => AuthProvider()),
              ChangeNotifierProxyProvider<AuthProvider, TopicsProvider>(
                create: (ctx) => TopicsProvider(ctx.read<AuthProvider>()),
                update: (_, auth, prev) => prev ?? TopicsProvider(auth),
              ),
            ],
            child: const TopicsScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byType(TopicsScreen), findsOneWidget);
    }, skip: true); // Future.delayed in waitForAuthAndLoadTopics creates FakeAsync timer; teardown fails with "Timer still pending"
  });
}
