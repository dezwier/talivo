import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets('item keys sit one over each tab, in order', (tester) async {
    final keys = List<GlobalKey>.generate(4, (_) => GlobalKey());
    final labels = <String>[];
    await tester.pumpWidget(localizedApp(
      Builder(builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        labels
          ..clear()
          ..addAll(
              [l10n.navCards, l10n.navLearn, l10n.navCourse, l10n.navProfile]);
        return Align(
          alignment: Alignment.bottomCenter,
          child: AppHomeBottomNav(
            currentIndex: 1,
            navPulseTicks: const [0, 0, 0, 0],
            onTap: (_) {},
            l10n: l10n,
            itemKeys: keys,
          ),
        );
      }),
    ));
    for (var i = 0; i < 4; i++) {
      final anchor = tester.getRect(find.byKey(keys[i]));
      final label = tester.getCenter(find.text(labels[i]));
      expect(anchor.contains(label), isTrue, reason: labels[i]);
    }
  });
}
