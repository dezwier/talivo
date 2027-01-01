import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/offline_note.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _Connectivity extends ConnectivityProvider {
  _Connectivity(this._online);

  bool _online;

  @override
  bool get isOnline => _online;

  set online(bool value) {
    _online = value;
    notifyListeners();
  }
}

void main() {
  testWidgets('shown while offline, gone once online', (tester) async {
    final connectivity = _Connectivity(false);
    addTearDown(connectivity.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ConnectivityProvider>.value(
        value: connectivity,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: OfflineNote()),
        ),
      ),
    );
    final note = lookupAppLocalizations(const Locale('en')).offlineNote;
    expect(find.text(note), findsOneWidget);

    connectivity.online = true;
    await tester.pump();
    expect(find.text(note), findsNothing);
  });
}
