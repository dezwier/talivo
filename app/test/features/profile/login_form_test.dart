import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/login_form.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  group('LoginForm', () {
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
          body: SingleChildScrollView(
            child: child,
          ),
        ),
      );
    }

    testWidgets('shows username and password fields and sign in button',
        (WidgetTester tester) async {
      var loginCalled = false;
      await tester.pumpWidget(
        wrapWithMaterialApp(
          LoginForm(
            usernameController: usernameController,
            passwordController: passwordController,
            isLoading: false,
            onLogin: () => loginCalled = true,
          ),
        ),
      );

      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.byType(ElevatedButton), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('onLogin is called when sign in button is tapped',
        (WidgetTester tester) async {
      var loginCalled = false;
      await tester.pumpWidget(
        wrapWithMaterialApp(
          LoginForm(
            usernameController: usernameController,
            passwordController: passwordController,
            isLoading: false,
            onLogin: () => loginCalled = true,
          ),
        ),
      );

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();

      expect(loginCalled, isTrue);
    });

    testWidgets('sign in button is disabled when isLoading is true',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapWithMaterialApp(
          LoginForm(
            usernameController: usernameController,
            passwordController: passwordController,
            isLoading: true,
            onLogin: () {},
          ),
        ),
      );

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull);
    });
  });
}
