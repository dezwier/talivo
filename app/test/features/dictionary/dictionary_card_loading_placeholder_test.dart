import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_loading_placeholder.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('loading cards are card-sized pulses, not a spinner',
      (tester) async {
    setTestViewSize(tester, const Size(390, 844));
    await pumpLocalizedApp(
      tester,
      const CustomScrollView(
        slivers: [DictionaryCardsLoadingSliver()],
      ),
      locale: const Locale('en'),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    final first = tester.getRect(
      find.byType(DictionaryCardLoadingPlaceholder).first,
    );
    // The card's width, inset like a real card; a square picture and its words.
    expect(first.width, 390 - 32);
    expect(first.height, greaterThan(first.width * 1.25));
  });
}
