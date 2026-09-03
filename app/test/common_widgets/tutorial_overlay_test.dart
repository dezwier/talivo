import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('highlight cut-out matches the target in a nested overlay',
      (tester) async {
    final targetKey = GlobalKey();
    OverlayEntry? entry;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(title: const Text('Chrome')),
          body: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) {
                  return _TutorialHost(
                    targetKey: targetKey,
                    onReady: (hostContext) {
                      entry?.remove();
                      entry = createTutorialOverlayEntry(
                        context: hostContext,
                        step: 0,
                        config: TutorialStepConfig(
                          hasIntro: false,
                          messages: const ['Highlight this'],
                          keys: [targetKey],
                          inflates: const [0],
                        ),
                        onRemove: () {},
                        onStepChanged: (_) {},
                      );
                      Overlay.of(hostContext).insert(entry!);
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    addTearDown(() => entry?.remove());

    final targetBox = targetKey.currentContext!.findRenderObject() as RenderBox;
    final overlay = Overlay.of(targetKey.currentContext!, rootOverlay: false);
    final overlayBox = overlay.context.findRenderObject() as RenderBox;
    final expectedTopLeft = targetBox.localToGlobal(Offset.zero) -
        overlayBox.localToGlobal(Offset.zero);
    final expected = expectedTopLeft & targetBox.size;
    final globalWouldBeTooLow =
        targetBox.localToGlobal(Offset.zero) & targetBox.size;

    final paint = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is TutorialBarrierPainter,
      ),
    );
    final painter = paint.painter! as TutorialBarrierPainter;

    expect(painter.highlightRect, expected);
    expect(overlayBox.localToGlobal(Offset.zero).dy, greaterThan(0));
    expect(globalWouldBeTooLow.top, greaterThan(expected.top));
  });
}

class _TutorialHost extends StatefulWidget {
  const _TutorialHost({
    required this.targetKey,
    required this.onReady,
  });

  final GlobalKey targetKey;
  final void Function(BuildContext context) onReady;

  @override
  State<_TutorialHost> createState() => _TutorialHostState();
}

class _TutorialHostState extends State<_TutorialHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onReady(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 32),
        ColoredBox(
          key: widget.targetKey,
          color: Colors.green,
          child: const SizedBox(width: 120, height: 48),
        ),
      ],
    );
  }
}
