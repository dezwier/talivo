import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

import '../../support/pump_app.dart';

typedef _Item = ({int id, String title, bool locked});

const _items = <_Item>[(id: 1, title: 'Open card', locked: false), (id: 2, title: 'Later card', locked: true)];

Future<List<_Item>> _open(WidgetTester tester, {int bin = 2, List<_Item> items = _items}) async {
  final opened = <_Item>[];
  await pumpLocalizedApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showLeitnerBinSheet<_Item>(
          context,
          bin: LeitnerBinData(bin: bin, count: items.length),
          settings: const LeitnerSettings(),
          items: items,
          tileOf: (context, item, onTap) => GestureDetector(onTap: onTap, child: Center(child: Text(item.title))),
          heightFor: (cellWidth) => cellWidth,
          keyOf: (item) => ValueKey('item-${item.id}'),
          isLocked: (item) => item.locked,
          onOpen: opened.add,
        ),
        child: const Text('open'),
      ),
    ),
    size: const Size(390, 844),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('a bin: its title, when it comes back, and its cards in a grid', (tester) async {
    await _open(tester);
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsOneWidget);
    expect(find.text('Bin 2'), findsOneWidget);
    expect(find.text('Review time: 12 hours'), findsOneWidget);
    expect(find.text('Open card'), findsOneWidget);
    expect(find.text('Later card'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Open card')).dy, tester.getTopLeft(find.text('Later card')).dy, reason: 'side by side');
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('bin 0: the new cards, no review time', (tester) async {
    await _open(tester, bin: 0);
    expect(find.text('New cards'), findsOneWidget);
    expect(find.textContaining('Review time'), findsNothing);
  });

  testWidgets('a locked card says so and does not open; an open one does', (tester) async {
    final opened = await _open(tester);
    final locked = find.byKey(const ValueKey('item-2'));
    expect(find.descendant(of: locked, matching: find.byIcon(Icons.lock_rounded)), findsOneWidget);
    expect(find.descendant(of: locked, matching: find.byTooltip('Unlocks on the path')), findsOneWidget);
    await tester.tap(locked, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tap(find.byKey(const ValueKey('item-1')));
    await tester.pumpAndSettle();
    expect(opened.single.id, 1);
  });

  testWidgets('an empty bin opens nothing', (tester) async {
    await _open(tester, items: const []);
    expect(find.byKey(LeitnerBinSheet.sheetKey), findsNothing);
  });
}
