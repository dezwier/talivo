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
    final title = find.textContaining(info.split('\n\n').first, findRichText: true);
    expect(title, findsNothing);

    await tester.tap(find.byType(OfflineSymbol));
    await tester.pump();
    expect(title, findsOneWidget);
    expect(find.textContaining(info.split('\n\n').last, findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
