import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';

void main() {
  double screenBottom(WidgetTester tester) =>
      tester.getRect(find.byType(ClearOfBottomBar)).bottom;
  Widget under(double barHeight, Widget child) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(bottom: barHeight)),
          child: child,
        ),
      );

  testWidgets(
      'a lesson ends where the floating bar starts, and its SafeArea no longer counts the bar',
      (tester) async {
    late double innerInset;
    const lesson = Key('lesson');
    await tester.pumpWidget(under(
      90,
      ClearOfBottomBar(
        child: Builder(builder: (context) {
          innerInset = MediaQuery.paddingOf(context).bottom;
          return const SizedBox.expand(key: lesson);
        }),
      ),
    ));

    expect(tester.getRect(find.byKey(lesson)).bottom, screenBottom(tester) - 90,
        reason: 'its bottom buttons sit above the bar, not under it');
    expect(innerInset, 0,
        reason: 'the Next button\'s SafeArea would add the bar again');
  });

  testWidgets(
      'with no bar over the content (Android, old iPhones) nothing changes',
      (tester) async {
    const lesson = Key('lesson');
    await tester.pumpWidget(
        under(0, const ClearOfBottomBar(child: SizedBox.expand(key: lesson))));
    expect(tester.getRect(find.byKey(lesson)).bottom, screenBottom(tester));
  });

  testWidgets(
      'the lesson keeps its state and its keyboard when the keyboard takes the bar\'s padding away',
      (tester) async {
    // A cloze exercise asks for the keyboard as its state starts. iOS takes the bar's bottom
    // padding away while the keyboard is up: were the lesson rebuilt then, it would lose the
    // focus, the keyboard would close, the padding come back, and the keyboard open again.
    final focus = FocusNode();
    addTearDown(focus.dispose);
    Widget lesson(double barHeight) => under(
          barHeight,
          ClearOfBottomBar(
            child: Material(child: TextField(key: const Key('answer'), focusNode: focus)),
          ),
        );

    await tester.pumpWidget(lesson(90));
    final field = tester.state(find.byKey(const Key('answer')));
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.pumpWidget(lesson(0)); // the keyboard is up
    expect(tester.state(find.byKey(const Key('answer'))), same(field),
        reason: 'the same exercise, not a new one');
    expect(focus.hasFocus, isTrue, reason: 'the keyboard stays');

    await tester.pumpWidget(lesson(90)); // and down again
    expect(tester.state(find.byKey(const Key('answer'))), same(field));
  });
}
