import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_thread_dismiss_swipe.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('title bar close control dismisses the thread', (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatTitleBar(
            conversations: const [],
            activeId: 1,
            showHistory: false,
            showDismiss: true,
            onDismiss: () => dismissed = true,
            onSelect: (_) {},
          ),
        ),
      ),
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-thread-dismiss')));
    await tester.pump();

    expect(dismissed, isTrue);
  });

  testWidgets('left-edge swipe dismisses the thread', (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TalksThreadDismissSwipe(
            onDismiss: () => dismissed = true,
            child: const Center(child: Text('thread')),
          ),
        ),
      ),
    );

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('short left-edge drag snaps back without dismissing',
      (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TalksThreadDismissSwipe(
            onDismiss: () => dismissed = true,
            child: const Center(child: Text('thread')),
          ),
        ),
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
            return MaterialApp(
              home: Scaffold(
                drawerEnableOpenDragGesture: lock.dragEnabled,
                drawer: const Drawer(child: Text('Info drawer')),
                body: talksThreadDismissScope(
                  enabled: true,
                  onDismiss: () => dismissed = true,
                  child: const Center(child: Text('thread')),
                ),
              ),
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
