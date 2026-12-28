import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/common_widgets/study_mode_edge_swipe.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

void main() {
  Future<List<StudyMode>> pump(
    WidgetTester tester, {
    StudyMode mode = StudyMode.vocabulary,
    List<StudyMode> modes = StudyMode.values,
    bool enabled = true,
    VoidCallback? onTap,
  }) async {
    final picked = <StudyMode>[];
    await tester.pumpWidget(MaterialApp(
      home: StudyModeEdgeSwipe(
        mode: mode,
        modes: modes,
        enabled: enabled,
        onChanged: picked.add,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: const SizedBox.expand(),
        ),
      ),
    ));
    return picked;
  }

  Future<void> swipe(WidgetTester tester, {required bool fromLeft, double by = 120}) async {
    final size = tester.getSize(find.byType(StudyModeEdgeSwipe));
    final start = Offset(fromLeft ? 4 : size.width - 4, size.height / 2);
    await tester.dragFrom(start, Offset(fromLeft ? by : -by, 0));
    await tester.pump();
  }

  testWidgets('from the left edge to the mode before, from the right edge to the one after', (tester) async {
    final picked = await pump(tester);
    await swipe(tester, fromLeft: true);
    expect(picked, [StudyMode.symbols]);
    await swipe(tester, fromLeft: false);
    expect(picked, [StudyMode.symbols, StudyMode.phrases]);
  });

  testWidgets('no mode past the ends, and only the modes the pair has', (tester) async {
    var picked = await pump(tester, mode: StudyMode.symbols);
    await swipe(tester, fromLeft: true);
    expect(picked, isEmpty);

    picked = await pump(tester, mode: StudyMode.vocabulary, modes: const [StudyMode.vocabulary, StudyMode.theory]);
    await swipe(tester, fromLeft: true);
    expect(picked, isEmpty, reason: 'no Symbols for this pair');
    await swipe(tester, fromLeft: false);
    expect(picked, [StudyMode.theory]);
  });

  testWidgets('a swipe away from the middle, a short one, or one while off does nothing; taps pass through',
      (tester) async {
    var taps = 0;
    var picked = await pump(tester, onTap: () => taps++);
    await tester.dragFrom(const Offset(200, 300), const Offset(150, 0));
    await swipe(tester, fromLeft: true, by: 30);
    expect(picked, isEmpty);
    await tester.tapAt(const Offset(4, 300));
    expect(taps, 1);

    picked = await pump(tester, enabled: false);
    await swipe(tester, fromLeft: true);
    expect(picked, isEmpty);
  });

  testWidgets('an overlay that closes gives the edges back to its listeners, after the frame', (tester) async {
    final lock = ScaffoldDrawerDragLockController();
    addTearDown(lock.dispose);
    final open = ValueNotifier<bool>(true);
    var rebuiltEnabled = <bool>[];
    await tester.pumpWidget(MaterialApp(
      home: ScaffoldDrawerDragLockScope(
        controller: lock,
        child: Stack(
          children: [
            ListenableBuilder(
              listenable: lock,
              builder: (context, _) {
                rebuiltEnabled.add(lock.dragEnabled);
                return const SizedBox.expand();
              },
            ),
            ValueListenableBuilder<bool>(
              valueListenable: open,
              builder: (context, isOpen, _) =>
                  isOpen ? const LockScaffoldDrawerDrag(child: SizedBox.expand()) : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(lock.dragEnabled, isFalse);
    expect(rebuiltEnabled.last, isFalse);

    open.value = false;
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(lock.dragEnabled, isTrue);
    expect(rebuiltEnabled.last, isTrue, reason: 'the listener rebuilt once the overlay was gone');
  });
}
