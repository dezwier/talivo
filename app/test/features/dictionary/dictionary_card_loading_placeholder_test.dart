import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_loading_placeholder.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('loading cards are small-card pulses, three across, not a spinner', (tester) async {
    setTestViewSize(tester, const Size(390, 844));
    await pumpLocalizedApp(
      tester,
      const CustomScrollView(slivers: [DictionaryCardsLoadingSliver()]),
      locale: const Locale('en'),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    final tiles = find.byKey(const ValueKey<String>(DictionaryCardsLoadingSliver.tileKey));
    final first = tester.getRect(tiles.at(0));
    // Three across the screen's margins, a square picture and its word.
    expect(first.width, closeTo((390 - 32 - 20) / 3, 0.01));
    expect(first.height, greaterThan(first.width));
    expect(tester.getRect(tiles.at(2)).top, first.top);
    expect(tester.getRect(tiles.at(3)).top, greaterThan(first.top));
  });
}
