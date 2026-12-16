import 'package:archipelago/src/common_widgets/info_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/pump_app.dart';

void main() {
  testWidgets('the Course help describes the board of theory cards, not the old articles', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpLocalizedApp(
      tester,
      InfoDrawer(
        scrollController: scroll,
        expandedSectionKeys: const {InfoDrawerSectionId.course},
        onExpandedSectionKeysChanged: (_) {},
      ),
      size: const Size(420, 4000),
    );
    await tester.pumpAndSettle();

    final help = find.textContaining('board of small grammar cards');
    expect(help, findsOneWidget);
    final text = tester.widget<Text>(help).data!;
    expect(text, contains('in a short lesson'));
    expect(text, contains('come back in Review'));
    expect(text, contains('Tap a square to read its card'));
    expect(text, contains('switch the top bar to Theory'), reason: 'the Course lives under Learn now');
    expect(text, isNot(contains('add it to your cards')));
    expect(text, isNot(contains('catalog')));
    expect(text, isNot(contains('unlock')));
  });
}
