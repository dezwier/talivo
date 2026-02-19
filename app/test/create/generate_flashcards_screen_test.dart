import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_section.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  group('GenerateFlashcardsScreen', () {
    Widget wrapWithMaterialApp(Widget child) {
      return MaterialApp(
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
            ChangeNotifierProvider(create: (_) => LanguagesProvider()),
          ],
          child: child,
        ),
      );
    }

    testWidgets('builds and shows scaffold with create content', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapWithMaterialApp(const GenerateFlashcardsScreen()),
      );
      await tester.pump();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byType(GenerateFlashcardsScreen), findsOneWidget);
      expect(find.byType(CreateConceptSection), findsOneWidget);
    });
  });
}
