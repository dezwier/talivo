import 'dart:ui' as ui;

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final text in ['Huis', 'Een zin die zeker over meerdere regels gaat lopen']) {
    testWidgets('the flag is centred on the first line: "$text"', (tester) async {
      const style = TextStyle(fontSize: 24);
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 200,
            child: Text.rich(
              key: const Key('t'),
              TextSpan(children: withLeadingFlag(
                [TextSpan(text: text, style: style)],
                languageCode: 'nl',
                size: 24,
              )),
            ),
          ),
        ),
      ));
      final flag = tester.getRect(find.byType(LanguageFlagWidget));
      final paragraph = tester.renderObject<RenderParagraph>(find.byKey(const Key('t')));
      final firstLine = paragraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 1, extentOffset: 2),
            boxHeightStyle: ui.BoxHeightStyle.max,
          )
          .first
          .toRect()
          .shift(paragraph.localToGlobal(Offset.zero));
      expect(flag.center.dy, moreOrLessEquals(firstLine.center.dy, epsilon: 0.01));
      expect(paragraph.size.height > firstLine.height * 1.5, text.length > 10);
    });
  }
}
