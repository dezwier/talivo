import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_view.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  group('AuthView', () {
    late TextEditingController usernameController;
    late TextEditingController passwordController;

    setUp(() {
      usernameController = TextEditingController();
      passwordController = TextEditingController();
    });

    tearDown(() {
      usernameController.dispose();
      passwordController.dispose();
    });

    Widget wrapWithMaterialApp(Widget child) {
      return MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChangeNotifierProvider<LanguagesProvider>(
            create: (_) => LanguagesProvider(),
            child: child,
          ),
        ),
      );
    }

    testWidgets('shows sign in and sign up tabs and sign in button',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapWithMaterialApp(
          AuthView(
            usernameController: usernameController,
            passwordController: passwordController,
            isLoading: false,
            onLogin: () {},
          ),
        ),
      );
      // Allow LanguagesProvider async load and widget to build
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(find.byType(TabBar), findsOneWidget);
      expect(find.byType(Tab), findsNWidgets(2));
      expect(find.text('Sign In'), findsAtLeastNWidgets(1));
    });
  });
}
