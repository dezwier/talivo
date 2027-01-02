import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/offline_symbol.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('a tap shows, in place, what works without a connection', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Align(alignment: Alignment.topRight, child: OfflineSymbol())),
      ),
    );
    final info = lookupAppLocalizations(const Locale('en')).offlineInfo;
    expect(find.text(info), findsNothing);

    await tester.tap(find.byType(OfflineSymbol));
    await tester.pump();
    expect(find.text(info), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
