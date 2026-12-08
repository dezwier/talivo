import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_thread_dismiss_swipe.dart';
import '../../support/pump_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('title bar close control dismisses the thread', (tester) async {
    var dismissed = false;
    await pumpLocalizedApp(
      tester,
      ChatTitleBar(
        showDismiss: true,
        onDismiss: () => dismissed = true,
      ),
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-thread-dismiss')));
    await tester.pump();

    expect(dismissed, isTrue);
  });

  testWidgets('left-edge swipe dismisses the thread', (tester) async {
    var dismissed = false;
    await pumpLocalizedApp(
      tester,
      TalksThreadDismissSwipe(
        onDismiss: () => dismissed = true,
        child: const Center(child: Text('thread')),
      ),
    );

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('short left-edge drag snaps back without dismissing',
      (tester) async {
    var dismissed = false;
    await pumpLocalizedApp(
      tester,
      TalksThreadDismissSwipe(
        onDismiss: () => dismissed = true,
        child: const Center(child: Text('thread')),
      ),
    );

    await tester.dragFrom(const Offset(8, 400), const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(find.text('thread'), findsOneWidget);
  });

  testWidgets('open thread locks the home drawer edge swipe', (tester) async {
    var dismissed = false;
    final lock = ScaffoldDrawerDragLockController();
    addTearDown(lock.dispose);

    await tester.pumpWidget(
      ScaffoldDrawerDragLockScope(
        controller: lock,
        child: ListenableBuilder(
          listenable: lock,
          builder: (context, _) {
            return localizedApp(
              Scaffold(
                drawerEnableOpenDragGesture: lock.dragEnabled,
                drawer: const Drawer(child: Text('Info drawer')),
                body: talksThreadDismissScope(
                  enabled: true,
                  onDismiss: () => dismissed = true,
                  child: const Center(child: Text('thread')),
                ),
              ),
              scaffold: false,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(lock.dragEnabled, isFalse);
    expect(find.text('Info drawer'), findsNothing);

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
    expect(find.text('Info drawer'), findsNothing);
  });
}
