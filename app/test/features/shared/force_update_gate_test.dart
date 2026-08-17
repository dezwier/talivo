import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/shared/data/app_update_policy.dart';
import 'package:archipelago/src/features/shared/presentation/widgets/force_update_gate.dart';
import 'package:archipelago/src/features/shared/providers/force_update_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  test('compareAppVersions treats 1.2 and 1.2.0 as equal', () {
    expect(compareAppVersions('1.2', '1.2.0'), 0);
    expect(compareAppVersions('1.3.0+37', '1.3.0'), 0);
  });

  test('isAppUpdateRequired uses the highest of min, latest, and store', () {
    expect(
      isAppUpdateRequired(
        currentVersion: '1.3.0',
        minVersion: '1.3.0',
        latestVersion: '1.3.0',
      ),
      isFalse,
    );
    expect(
      isAppUpdateRequired(
        currentVersion: '1.2.0',
        minVersion: '1.3.0',
      ),
      isTrue,
    );
    expect(
      isAppUpdateRequired(
        currentVersion: '1.3.0',
        minVersion: '1.3.0',
        storeVersion: '1.4.0',
      ),
      isTrue,
    );
    expect(
      isAppUpdateRequired(
        currentVersion: '1.4.0',
        minVersion: '1.3.0',
        storeVersion: '1.4.0',
      ),
      isFalse,
    );
  });

  test('isAppUpdateRequired fails open when no required version is set', () {
    expect(isAppUpdateRequired(currentVersion: '1.0.0'), isFalse);
  });

  testWidgets('ForceUpdateGate blocks the app and shows update CTA', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ForceUpdateProvider(updateRequired: true),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ForceUpdateGate(child: Text('app-content')),
        ),
      ),
    );

    expect(find.text('app-content'), findsNothing);
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('ForceUpdateGate shows child when no update is required', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => ForceUpdateProvider(),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ForceUpdateGate(child: Text('app-content')),
        ),
      ),
    );

    expect(find.text('app-content'), findsOneWidget);
    expect(find.text('Update required'), findsNothing);
  });
}
