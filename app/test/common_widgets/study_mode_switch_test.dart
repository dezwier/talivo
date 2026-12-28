import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

import '../support/pump_app.dart';

void main() {
  testWidgets('four modes fit a 320 wide screen, each label whole', (tester) async {
    final picked = <StudyMode>[];
    await pumpLocalizedApp(
      tester,
      Center(
        child: StudyModeSwitch(mode: StudyMode.vocabulary, modes: StudyMode.values, onChanged: picked.add),
      ),
      size: const Size(320, 640),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(StudyModeSwitch)).width, lessThanOrEqualTo(320));
    for (final label in ['Symbols', 'Words', 'Phrases', 'Rules']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.size.width, greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
          reason: '$label is cut off');
    }

    await tester.tap(find.text('Phrases'));
    expect(picked, [StudyMode.phrases]);
  });
}
