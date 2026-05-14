import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Minimal integration smoke: uses [IntegrationTestWidgetsFlutterBinding] without
/// booting production [main] (Firebase, Sentry, push). Expand to real flows when
/// CI can supply emulators and test credentials.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('smoke: pump minimal scaffold', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('integration_smoke')),
        ),
      ),
    );
    expect(find.text('integration_smoke'), findsOneWidget);
  });
}
