import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/trophy_art.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('a cup with less room than its height asks for keeps its flag in the plinth window', (tester) async {
    // The year cup of the trophy drawer: 450 tall is 375 wide, on a phone with 268 to give.
    await tester.pumpWidget(localizedApp(
      const Center(
        child: SizedBox(
          width: 268,
          child: TrophyArt(
            category: 'learn',
            periodType: 'year',
            subject: 'words',
            languageCode: 'it',
            height: 450,
          ),
        ),
      ),
    ));
    await tester.pump();

    final art = tester.getRect(find.byType(TrophyArt));
    final flag = tester.getRect(find.byType(ClipRRect));
    expect(art.width, 268);
    // The window is in the middle of the image, 15% of its width.
    expect(flag.center.dx, moreOrLessEquals(art.center.dx, epsilon: 0.5));
    expect(flag.width, moreOrLessEquals(art.width * 0.15, epsilon: 0.5));
  });
}
